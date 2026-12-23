//===----------------------------------------------------------------------===//
//
// This source file is part of the SwiftNIO open source project
//
// Copyright (c) 2021-2023 Apple Inc. and the SwiftNIO project authors
// Licensed under Apache License v2.0
//
// See LICENSE.txt for license information
// See CONTRIBUTORS.txt for the list of SwiftNIO project authors
//
// SPDX-License-Identifier: Apache-2.0
//
//===----------------------------------------------------------------------===//

import NIOCore

/// A decoder that matches inbound RPC replies to outbound NFSv3 calls and decodes them.
///
/// Because ONC RPC replies don’t repeat the program and procedure numbers on the wire, this decoder
/// observes outbound ``RPCNFS3Call`` messages to track each transaction ID (`xid`) and decode the
/// corresponding inbound ``RPCNFS3Reply``.
public struct NFS3ReplyDecoder: WriteObservingByteToMessageDecoder {
    public typealias OutboundIn = RPCNFS3Call
    public typealias InboundOut = RPCNFS3Reply

    private var procedures: [UInt32: RPCNFS3ProcedureID]
    private let allowDuplicateReplies: Bool

    /// Creates a new reply decoder.
    ///
    /// - Parameters:
    ///   - prepopulatedProcecedures: Optional transaction IDs and procedure identifiers to pre-seed
    ///     the decoder, useful for testing.
    ///   - allowDuplicateReplies: A Boolean value that indicates whether to accept multiple replies
    ///     for the same transaction ID instead of throwing an error.
    public init(
        prepopulatedProcecedures: [UInt32: RPCNFS3ProcedureID]? = nil,
        allowDuplicateReplies: Bool = false
    ) {
        self.procedures = prepopulatedProcecedures ?? [:]
        self.allowDuplicateReplies = allowDuplicateReplies
    }

    public mutating func decode(context: ChannelHandlerContext, buffer: inout ByteBuffer) throws -> DecodingState {
        guard let message = try buffer.readRPCMessage() else {
            return .needMoreData
        }

        guard case (.reply(let reply), var body) = message else {
            throw NFS3Error.wrongMessageType(message.0)
        }

        let progAndProc: RPCNFS3ProcedureID
        if allowDuplicateReplies {
            // for tests mainly
            guard let p = self.procedures[reply.xid] else {
                throw NFS3Error.unknownXID(reply.xid)
            }
            progAndProc = p
        } else {
            guard let p = self.procedures.removeValue(forKey: reply.xid) else {
                throw NFS3Error.unknownXID(reply.xid)
            }
            progAndProc = p
        }

        let nfsReply = try body.readNFS3Reply(programAndProcedure: progAndProc, rpcReply: reply)
        context.fireChannelRead(self.wrapInboundOut(nfsReply))
        return .continue
    }

    public mutating func write(data: RPCNFS3Call) {
        self.procedures[data.rpcCall.xid] = data.rpcCall.programAndProcedure
    }
}

@available(*, unavailable)
extension NFS3ReplyDecoder: Sendable {}
