//===----------------------------------------------------------------------===//
//
// This source file is part of the SwiftNIO open source project
//
// Copyright (c) 2026 Apple Inc. and the SwiftNIO project authors
// Licensed under Apache License v2.0
//
// See LICENSE.txt for license information
// See CONTRIBUTORS.txt for the list of SwiftNIO project authors
//
// SPDX-License-Identifier: Apache-2.0
//
//===----------------------------------------------------------------------===//

import NIOCore
import NIOEmbedded
import NIONFS3
import XCTest

final class NFS3ReplyDecoderTests: XCTestCase {
    func testMountReplyTruncatedAuthFlavorsMaxCount() throws {
        // 52-byte framed MOUNT-success reply with authFlavors count = UInt32.max and 1 flavor.
        var buffer = ByteBuffer()
        let xid: UInt32 = 1
        buffer.writeRPCFragmentHeader(.init(length: 48, last: true))
        buffer.writeInteger(xid)
        buffer.writeInteger(RPCMessageType.reply.rawValue)
        buffer.writeInteger(UInt32(0))  // MSG_ACCEPTED
        buffer.writeInteger(UInt64(0))  // verifier (flavor=0, length=0)
        buffer.writeInteger(UInt32(0))  // SUCCESS
        buffer.writeInteger(NFS3Status.ok.rawValue)
        buffer.writeNFS3FileHandle(NFS3FileHandle(42))
        buffer.writeInteger(UInt32.max)
        buffer.writeInteger(RPCAuthFlavor.unix.rawValue)
        XCTAssertEqual(buffer.readableBytes, 52)

        let channel = EmbeddedChannel(
            handler: ByteToMessageHandler(
                NFS3ReplyDecoder(prepopulatedProcecedures: [xid: .mountMount])
            )
        )
        defer { _ = try? channel.finish() }

        XCTAssertThrowsError(try channel.writeInbound(buffer)) { error in
            guard case NFS3Error.illegalRPCTooShort = error else {
                XCTFail("Expected NFS3Error.illegalRPCTooShort, got \(error)")
                return
            }
        }
    }

    func testMountReplyEmptyAuthFlavorsMaxCount() throws {
        // 48-byte framed MOUNT-success reply with authFlavors count = UInt32.max and 0 flavors.
        var buffer = ByteBuffer()
        let xid: UInt32 = 2
        buffer.writeRPCFragmentHeader(.init(length: 44, last: true))
        buffer.writeInteger(xid)
        buffer.writeInteger(RPCMessageType.reply.rawValue)
        buffer.writeInteger(UInt32(0))  // MSG_ACCEPTED
        buffer.writeInteger(UInt64(0))  // verifier (flavor=0, length=0)
        buffer.writeInteger(UInt32(0))  // SUCCESS
        buffer.writeInteger(NFS3Status.ok.rawValue)
        buffer.writeNFS3FileHandle(NFS3FileHandle(42))
        buffer.writeInteger(UInt32.max)
        XCTAssertEqual(buffer.readableBytes, 48)

        let channel = EmbeddedChannel(
            handler: ByteToMessageHandler(
                NFS3ReplyDecoder(prepopulatedProcecedures: [xid: .mountMount])
            )
        )
        defer { _ = try? channel.finish() }

        XCTAssertThrowsError(try channel.writeInbound(buffer)) { error in
            guard case NFS3Error.illegalRPCTooShort = error else {
                XCTFail("Expected NFS3Error.illegalRPCTooShort, got \(error)")
                return
            }
        }
    }

    func testReadNFS3ListTruncatedUntrustedCounts() throws {
        for count in [UInt32.max, UInt32(Int32.max)] {
            var flavorBuffer = ByteBuffer()
            flavorBuffer.writeInteger(count)
            XCTAssertThrowsError(
                try flavorBuffer.readNFS3List { buffer in
                    try buffer.readRPCAuthFlavor()
                }
            ) { error in
                guard case NFS3Error.illegalRPCTooShort = error else {
                    XCTFail("Expected NFS3Error.illegalRPCTooShort, got \(error)")
                    return
                }
            }

            var uint64Buffer = ByteBuffer()
            uint64Buffer.writeInteger(count)
            XCTAssertThrowsError(
                try uint64Buffer.readNFS3List { buffer in
                    try buffer.readNFS3Integer(as: UInt64.self)
                }
            ) { error in
                guard case NFS3Error.illegalRPCTooShort = error else {
                    XCTFail("Expected NFS3Error.illegalRPCTooShort, got \(error)")
                    return
                }
            }
        }
    }

    func testReadNFS3ListValidLists() throws {
        // Empty list
        var emptyBuffer = ByteBuffer()
        emptyBuffer.writeInteger(UInt32(0))
        let emptyResult: [UInt32] = try emptyBuffer.readNFS3List { try $0.readNFS3Integer(as: UInt32.self) }
        XCTAssertEqual(emptyResult, [])
        XCTAssertEqual(emptyBuffer.readableBytes, 0)

        // Small list
        var smallBuffer = ByteBuffer()
        let smallExpected: [RPCAuthFlavor] = [.noAuth, .unix, .rpcSecGSS]
        smallBuffer.writeInteger(UInt32(smallExpected.count))
        for flavor in smallExpected {
            smallBuffer.writeInteger(flavor.rawValue)
        }
        let smallResult = try smallBuffer.readNFS3List { try $0.readRPCAuthFlavor() }
        XCTAssertEqual(smallResult, smallExpected)
        XCTAssertEqual(smallBuffer.readableBytes, 0)

        // Large list exceeding the initial capacity cap (1024)
        let largeCount: UInt32 = 2_000
        var largeBuffer = ByteBuffer()
        largeBuffer.writeInteger(largeCount)
        for value in 0..<largeCount {
            largeBuffer.writeInteger(value)
        }
        let largeResult = try largeBuffer.readNFS3List { try $0.readNFS3Integer(as: UInt32.self) }
        XCTAssertEqual(largeResult, Array(0..<largeCount))
        XCTAssertEqual(largeBuffer.readableBytes, 0)
    }
}
