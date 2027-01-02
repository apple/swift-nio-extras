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
import NIOHTTP1
import XCTest

@testable import NIOHTTPCompression

/// Bodies that browsers and curl decode: raw deflate sent as `deflate`, and gzip with several members.
/// Also a ratio limit that is too large to multiply.
final class HTTPDecompressionFormatsTest: XCTestCase {
    /// `raw deflate body`, raw deflate with no zlib wrapper.
    private static let rawDeflate: [UInt8] = [
        43, 74, 44, 87, 72, 73, 77, 203, 73, 44, 73, 85, 72, 202, 79, 169, 4, 0,
    ]
    /// `first member, ` as one gzip member.
    private static let firstMember: [UInt8] = [
        31, 139, 8, 0, 0, 0, 0, 0, 2, 255, 75, 203, 44, 42, 46, 81, 200, 77, 205, 77, 74, 45, 210, 81, 0, 0, 222,
        255, 10, 98, 14, 0, 0, 0,
    ]
    /// `second member` as one gzip member.
    private static let secondMember: [UInt8] = [
        31, 139, 8, 0, 0, 0, 0, 0, 2, 255, 43, 78, 77, 206, 207, 75, 81, 200, 77, 205, 77, 74, 45, 2, 0, 36, 116,
        250, 159, 13, 0, 0, 0,
    ]

    /// Sends a response with `encoding` whose body arrives in `parts`, and returns the decoded body.
    private func decode(
        _ parts: [[UInt8]],
        encoding: String,
        limit: NIOHTTPDecompression.DecompressionLimit = .none
    ) throws -> String {
        let channel = EmbeddedChannel()
        defer { _ = try? channel.finish() }
        try channel.pipeline.syncOperations.addHandler(NIOHTTPResponseDecompressor(limit: limit))
        let headers = HTTPHeaders([("Content-Encoding", encoding)])
        try channel.writeInbound(HTTPClientResponsePart.head(.init(version: .http1_1, status: .ok, headers: headers)))
        for part in parts {
            try channel.writeInbound(HTTPClientResponsePart.body(ByteBuffer(bytes: part)))
        }
        try channel.writeInbound(HTTPClientResponsePart.end(nil))

        var body = ""
        while let part = try channel.readInbound(as: HTTPClientResponsePart.self) {
            if case .body(let buffer) = part {
                body += String(buffer: buffer)
            }
        }
        return body
    }

    // MARK: Raw deflate

    func testRawDeflateIsDecodedAsDeflate() throws {
        XCTAssertEqual(try self.decode([Self.rawDeflate], encoding: "deflate"), "raw deflate body")
    }

    func testRawDeflateIsDecodedWhenItArrivesOneByteAtATime() throws {
        XCTAssertEqual(try self.decode(Self.rawDeflate.map { [$0] }, encoding: "deflate"), "raw deflate body")
    }

    func testZlibWrappedDeflateIsStillDecoded() throws {
        // `testDecompressionTrailingData`'s body without the trailing bytes: zlib-wrapped, empty.
        XCTAssertEqual(try self.decode([[120, 156, 99, 0, 0, 0, 1, 0, 1]], encoding: "deflate"), "\0")
    }

    func testOneByteDeflateBodyIsTruncated() {
        XCTAssertThrowsError(try self.decode([[43]], encoding: "deflate")) {
            XCTAssertEqual($0 as? NIOHTTPDecompression.ExtraDecompressionError, .truncatedData)
        }
    }

    // MARK: Multi-member gzip

    func testGzipMembersAreDecodedOneAfterTheOther() throws {
        XCTAssertEqual(
            try self.decode([Self.firstMember + Self.secondMember], encoding: "gzip"),
            "first member, second member"
        )
    }

    func testGzipMembersSplitAcrossPartsAreDecoded() throws {
        let body = Self.firstMember + Self.secondMember
        // Split right after the first member, and inside the magic bytes of the second.
        for split in [Self.firstMember.count, Self.firstMember.count + 1] {
            XCTAssertEqual(
                try self.decode([Array(body[..<split]), Array(body[split...])], encoding: "gzip"),
                "first member, second member",
                "split at \(split)"
            )
        }
    }

    func testGarbageAfterAGzipMemberIsStillTrailingData() {
        XCTAssertThrowsError(try self.decode([Self.firstMember + [1, 2, 3]], encoding: "gzip")) {
            XCTAssertEqual($0 as? NIOHTTPDecompression.ExtraDecompressionError, .invalidTrailingData)
        }
    }

    func testOneMagicByteAfterAGzipMemberIsTrailingData() {
        XCTAssertThrowsError(try self.decode([Self.firstMember + [0x1f]], encoding: "gzip")) {
            XCTAssertEqual($0 as? NIOHTTPDecompression.ExtraDecompressionError, .invalidTrailingData)
        }
    }

    func testTruncatedSecondGzipMemberIsTruncated() {
        XCTAssertThrowsError(
            try self.decode([Self.firstMember + Self.secondMember.dropLast(4)], encoding: "gzip")
        ) {
            XCTAssertEqual($0 as? NIOHTTPDecompression.ExtraDecompressionError, .truncatedData)
        }
    }

    func testAllGzipMembersCountAgainstTheLimit() {
        // 27 bytes come out of the two members, 13 of them from the second one.
        XCTAssertThrowsError(
            try self.decode([Self.firstMember + Self.secondMember], encoding: "gzip", limit: .size(20))
        ) {
            XCTAssertEqual($0 as? NIOHTTPDecompression.DecompressionError, .limit)
        }
    }

    // MARK: Ratio limit

    func testRatioTooLargeToMultiplyAllowsAnySize() throws {
        XCTAssertEqual(
            try self.decode([Self.firstMember + Self.secondMember], encoding: "gzip", limit: .ratio(.max)),
            "first member, second member"
        )
        XCTAssertFalse(NIOHTTPDecompression.DecompressionLimit.ratio(.max).exceeded(compressed: 2, decompressed: .max))
        XCTAssertTrue(NIOHTTPDecompression.DecompressionLimit.ratio(2).exceeded(compressed: 2, decompressed: 5))
    }
}
