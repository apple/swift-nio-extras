//===----------------------------------------------------------------------===//
//
// This source file is part of the SwiftNIO open source project
//
// Copyright (c) 2019-2026 Apple Inc. and the SwiftNIO project authors
// Licensed under Apache License v2.0
//
// See LICENSE.txt for license information
// See CONTRIBUTORS.txt for the list of SwiftNIO project authors
//
// SPDX-License-Identifier: Apache-2.0
//
//===----------------------------------------------------------------------===//

import NIOCore
import NIOHTTP1

/// Channel hander to decompress incoming HTTP data.
public final class NIOHTTPRequestDecompressor: ChannelDuplexHandler, RemovableChannelHandler {
    /// Expect to receive `HTTPServerRequestPart` from the network
    public typealias InboundIn = HTTPServerRequestPart
    /// Pass `HTTPServerRequestPart` to the next pipeline state in an inbound direction.
    public typealias InboundOut = HTTPServerRequestPart
    /// Pass through `HTTPServerResponsePart` outbound.
    public typealias OutboundIn = HTTPServerResponsePart
    /// Pass through `HTTPServerResponsePart` outbound.
    public typealias OutboundOut = HTTPServerResponsePart

    private var decompressor: Decompressor<HTTPRequestHead>

    /// Initialise
    /// - Parameter limit: Limit on the amount of decompression allowed.
    public init(limit: NIOHTTPDecompression.DecompressionLimit) {
        self.decompressor = Decompressor(limit: limit)
    }

    public func channelRead(context: ChannelHandlerContext, data: NIOAny) {
        self.decompressor.channelRead(context: context, part: Self.unwrapInboundIn(data))
    }
}

@available(*, unavailable)
extension NIOHTTPRequestDecompressor: Sendable {}

/// Duplex channel handler which will accept deflate and gzip encoded responses and decompress them.
public final class NIOHTTPResponseDecompressor: ChannelDuplexHandler, RemovableChannelHandler {
    /// Expect `HTTPClientResponsePart` inbound.
    public typealias InboundIn = HTTPClientResponsePart
    /// Sends `HTTPClientResponsePart` to the next pipeline stage inbound.
    public typealias InboundOut = HTTPClientResponsePart
    /// Expect `HTTPClientRequestPart` outbound.
    public typealias OutboundIn = HTTPClientRequestPart
    /// Send `HTTPClientRequestPart` to the next stage outbound.
    public typealias OutboundOut = HTTPClientRequestPart

    private var decompressor: Decompressor<HTTPResponseHead>

    /// Initialise
    /// - Parameter limit: Limit on the amount of decompression allowed.
    public init(limit: NIOHTTPDecompression.DecompressionLimit) {
        self.decompressor = Decompressor(limit: limit)
    }

    public func write(context: ChannelHandlerContext, data: NIOAny, promise: EventLoopPromise<Void>?) {
        let request = self.unwrapOutboundIn(data)
        switch request {
        case .head(var head):
            if head.headers.contains(name: "Accept-Encoding") {
                context.write(data, promise: promise)
            } else {
                head.headers.replaceOrAdd(name: "Accept-Encoding", value: "deflate, gzip")
                context.write(self.wrapOutboundOut(.head(head)), promise: promise)
            }
        default:
            context.write(data, promise: promise)
        }
    }

    public func channelRead(context: ChannelHandlerContext, data: NIOAny) {
        self.decompressor.channelRead(context: context, part: Self.unwrapInboundIn(data))
    }
}

@available(*, unavailable)
extension NIOHTTPResponseDecompressor: Sendable {}

// MARK: - Shared implementation -

private protocol HTTPHead: Equatable {
    var headers: HTTPHeaders { get }
}

extension HTTPRequestHead: HTTPHead {}
extension HTTPResponseHead: HTTPHead {}

/// This class encapsulates the state of a single http message decompression
private final class HTTPDecompressionDecoder: NIOSingleStepByteToMessageDecoder {
    typealias InboundOut = ByteBuffer

    private let allocator: ByteBufferAllocator
    private let algorithm: NIOHTTPDecompression.CompressionAlgorithm
    private let decompressor: NIOHTTPDecompression.Decompressor
    /// The number of already consumed compressed bytes
    private var compressedLength: Int
    /// Whether zlib was set up. A `deflate` message waits for its first two bytes to pick the format.
    private var isDecoderInitialized: Bool
    /// Whether the last member ended. A `gzip` message can go on with another member.
    private var complete: Bool
    /// Whether bytes follow the end of the compressed data that are not another gzip member.
    private(set) var foundTrailingData = false

    init(
        algorithm: NIOHTTPDecompression.CompressionAlgorithm,
        limit: NIOHTTPDecompression.DecompressionLimit,
        allocator: ByteBufferAllocator
    ) throws {
        self.allocator = allocator
        self.algorithm = algorithm
        self.decompressor = NIOHTTPDecompression.Decompressor(limit: limit)
        self.compressedLength = 0
        self.complete = false
        self.isDecoderInitialized = false
        if algorithm == .gzip {
            try self.decompressor.initializeDecoder()
            self.isDecoderInitialized = true
        }
    }

    deinit {
        self.decompressor.deinitializeDecoder()
    }

    /// Whether `buffer` starts with the two bytes of a zlib header (RFC 1950) or of a gzip member (RFC 1952).
    /// `nil` while fewer than two bytes are there.
    private static func startsWrapped(_ buffer: ByteBuffer) -> Bool? {
        guard let first = buffer.getInteger(at: buffer.readerIndex, as: UInt8.self),
            let second = buffer.getInteger(at: buffer.readerIndex + 1, as: UInt8.self)
        else {
            return nil
        }
        let isGzip = first == 0x1f && second == 0x8b
        // Compression method 8 (deflate), a window of at most 32 KiB, and a check value that makes the
        // 16-bit header a multiple of 31.
        let isZlib = first & 0x0f == 8 && first >> 4 <= 7 && (UInt16(first) << 8 | UInt16(second)) % 31 == 0
        return isGzip || isZlib
    }

    /// Whether `buffer` starts with the magic bytes of a gzip member. `nil` while fewer than two bytes are
    /// there.
    private static func startsWithGzipMember(_ buffer: ByteBuffer) -> Bool? {
        guard let first = buffer.getInteger(at: buffer.readerIndex, as: UInt8.self),
            let second = buffer.getInteger(at: buffer.readerIndex + 1, as: UInt8.self)
        else {
            return nil
        }
        return first == 0x1f && second == 0x8b
    }

    func decode(buffer: inout ByteBuffer) throws -> ByteBuffer? {
        guard buffer.readableBytes > 0 else {
            return nil
        }

        if !self.isDecoderInitialized {
            // `deflate` should be zlib-wrapped, but raw deflate is common enough that browsers and curl
            // accept it. A zlib (or gzip) header is told apart from raw deflate by its first two bytes.
            guard let wrapped = Self.startsWrapped(buffer) else { return nil }
            try self.decompressor.initializeDecoder(
                windowBits: wrapped
                    ? NIOHTTPDecompression.Decompressor.windowBitsWithAutomaticCompressionFormatDetection
                    : NIOHTTPDecompression.Decompressor.windowBitsForRawDeflate
            )
            self.isDecoderInitialized = true
        }

        if self.complete {
            // A gzip body may hold several members one after the other (RFC 1952, section 2.2). Anything else
            // after the end is left unread, and reported as invalid trailing data.
            guard self.algorithm == .gzip, let nextMember = Self.startsWithGzipMember(buffer) else {
                // One byte only: it may be the start of the next member, or of trailing data.
                if self.algorithm == .gzip, buffer.getInteger(at: buffer.readerIndex, as: UInt8.self) == 0x1f {
                    return nil
                }
                self.foundTrailingData = true
                return nil
            }
            guard nextMember else {
                self.foundTrailingData = true
                return nil
            }
            try self.decompressor.startNextMember()
            self.complete = false
        }

        let compressedLength = self.compressedLength + buffer.readableBytes
        var output = self.allocator.buffer(capacity: 16384)
        let readableBytesBefore = buffer.readableBytes
        let result = try self.decompressor.decompress(
            part: &buffer,
            buffer: &output,
            compressedLength: compressedLength
        )
        self.compressedLength += readableBytesBefore - buffer.readableBytes
        if result.complete {
            self.complete = true
        }
        return output
    }

    func decodeLast(buffer: inout ByteBuffer, seenEOF: Bool) throws -> ByteBuffer? {
        if let output = try self.decode(buffer: &buffer) {
            return output
        }
        // The byte that could have started another gzip member was the last one. Trailing data found
        // earlier was already reported when it arrived.
        if self.complete && buffer.readableBytes > 0 && !self.foundTrailingData {
            throw NIOHTTPDecompression.ExtraDecompressionError.invalidTrailingData
        }
        if !self.complete {
            throw NIOHTTPDecompression.ExtraDecompressionError.truncatedData
        }
        return nil
    }
}

private final class Decompressor<InboundHead: HTTPHead> {
    typealias Inbound = HTTPPart<InboundHead, ByteBuffer>

    private let limit: NIOHTTPDecompression.DecompressionLimit
    private var processor: NIOSingleStepByteToMessageProcessor<HTTPDecompressionDecoder>?
    private var decoder: HTTPDecompressionDecoder?

    init(limit: NIOHTTPDecompression.DecompressionLimit) {
        self.limit = limit
        self.processor = nil
    }

    func channelRead(context: ChannelHandlerContext, part: Inbound) {
        switch part {
        case .head(let head):
            let contentType = head.headers[canonicalForm: "Content-Encoding"].first?.lowercased()
            let algorithm = NIOHTTPDecompression.CompressionAlgorithm(header: contentType)

            do {
                if let algorithm {
                    let decoder = try HTTPDecompressionDecoder(
                        algorithm: algorithm,
                        limit: self.limit,
                        allocator: context.channel.allocator
                    )
                    self.processor = NIOSingleStepByteToMessageProcessor(decoder)
                    self.decoder = decoder
                }

                context.fireChannelRead(NIOAny(part))
            } catch {
                context.fireErrorCaught(error)
            }
        case .body(let buffer):
            guard let processor = self.processor else {
                context.fireChannelRead(NIOAny(part))
                return
            }
            let decoder = self.decoder

            do {
                try processor.process(buffer: buffer) { output in
                    context.fireChannelRead(NIOAny(Inbound.body(output)))
                }

                // Bytes left after the compressed body are invalid trailing data. Bytes can also be left because
                // the decoder needs one more to tell what they are.
                if processor.unprocessedBytes > 0, decoder?.foundTrailingData == true {
                    context.fireErrorCaught(NIOHTTPDecompression.ExtraDecompressionError.invalidTrailingData)
                }
            } catch {
                context.fireErrorCaught(error)
            }
        case .end:
            if let processor = self.processor {
                self.processor = nil
                self.decoder = nil

                do {
                    try processor.finishProcessing(seenEOF: true) { output in
                        context.fireChannelRead(NIOAny(Inbound.body(output)))
                    }
                } catch {
                    context.fireErrorCaught(error)
                }
            }
            context.fireChannelRead(NIOAny(part))
        }
    }
}
