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

/// A channel handler that dispatches decoded NFSv3 calls to a file system without authentication.
///
/// `NFS3FileSystemNoAuthHandler` forwards each inbound ``RPCNFS3Call`` to the provided
/// ``NFS3FileSystemNoAuth`` implementation and writes the resulting ``RPCNFS3Reply`` back through
/// the pipeline. Pair it with ``NFS3CallDecoder`` and ``NFS3ReplyEncoder``, or use
/// ``NFS3FileSystemServerHandler`` for an all-in-one byte-level handler.
///
/// This handler ignores [ONC RPC](https://datatracker.ietf.org/doc/html/rfc5531) credentials and
/// verifiers, always replies with `AUTH_NONE`, and allows every call. Because NFSv3 traditionally
/// trusts client-supplied UNIX user and group IDs without cryptographic proof, ignoring them
/// doesn’t weaken authentication security. However, clients may still rely on the server to enforce
/// UNIX permission checks using those IDs, which this handler doesn’t support — use a different
/// handler if you need UNIX user or group access control.
public final class NFS3FileSystemNoAuthHandler<FS: NFS3FileSystemNoAuth>: ChannelDuplexHandler, NFS3FileSystemResponder
{
    public typealias OutboundIn = Never
    public typealias InboundIn = RPCNFS3Call
    public typealias OutboundOut = RPCNFS3Reply

    private let filesystem: FS
    private let rpcReplySuccess: RPCReplyStatus = .messageAccepted(
        .init(
            verifier: .init(
                flavor: .noAuth,
                opaque: nil
            ),
            status: .success
        )
    )
    private var invoker: NFS3FileSystemInvoker<FS, NFS3FileSystemNoAuthHandler<FS>>?
    private var context: ChannelHandlerContext? = nil

    /// Creates a handler backed by the given file system.
    ///
    /// - Parameter fs: The file system implementation that handles incoming NFSv3 calls.
    public init(_ fs: FS) {
        self.filesystem = fs
    }

    public func handlerAdded(context: ChannelHandlerContext) {
        self.context = context
        self.invoker = NFS3FileSystemInvoker(sink: self, fileSystem: self.filesystem, eventLoop: context.eventLoop)
    }

    public func handlerRemoved(context: ChannelHandlerContext) {
        self.invoker = nil
        self.context = nil
    }

    func sendSuccessfulReply(_ reply: NFS3Reply, call: RPCNFS3Call) {
        if let context = self.context {
            let reply = RPCNFS3Reply(
                rpcReply: .init(
                    xid: call.rpcCall.xid,
                    status: self.rpcReplySuccess
                ),
                nfsReply: reply
            )
            context.writeAndFlush(self.wrapOutboundOut(reply), promise: nil)
        }
    }

    func sendError(_ error: Error, call: RPCNFS3Call) {
        if let context = self.context {
            let nfsErrorReply = RPCNFS3Reply(
                rpcReply: .init(
                    xid: call.rpcCall.xid,
                    status: self.rpcReplySuccess
                ),
                nfsReply: .mount(
                    .init(
                        result: .fail(
                            .errorSERVERFAULT,
                            NFS3Nothing()
                        )
                    )
                )
            )
            context.writeAndFlush(self.wrapOutboundOut(nfsErrorReply), promise: nil)
            context.fireErrorCaught(error)
        }
    }

    public func channelRead(context: ChannelHandlerContext, data: NIOAny) {
        let call = self.unwrapInboundIn(data)
        // ! is safe here because it's set on `handlerAdded` (and unset in `handlerRemoved`). Calling this outside that
        // is programmer error.
        self.invoker!.handleNFS3Call(call)
    }

    public func errorCaught(context: ChannelHandlerContext, error: Error) {
        switch error as? NFS3Error {
        case .unknownProgramOrProcedure(.call(let call)):
            let acceptedReply = RPCAcceptedReply(
                verifier: RPCOpaqueAuth(flavor: .noAuth, opaque: nil),
                status: .procedureUnavailable
            )
            let reply = RPCNFS3Reply(
                rpcReply: RPCReply(xid: call.xid, status: .messageAccepted(acceptedReply)),
                nfsReply: .null
            )
            context.writeAndFlush(self.wrapOutboundOut(reply), promise: nil)
            return
        default:
            ()
        }
        context.fireErrorCaught(error)
    }
}

@available(*, unavailable)
extension NFS3FileSystemNoAuthHandler: Sendable {}
