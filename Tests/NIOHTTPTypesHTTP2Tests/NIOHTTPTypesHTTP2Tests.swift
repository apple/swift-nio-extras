//===----------------------------------------------------------------------===//
//
// This source file is part of the SwiftNIO open source project
//
// Copyright (c) 2023 Apple Inc. and the SwiftNIO project authors
// Licensed under Apache License v2.0
//
// See LICENSE.txt for license information
// See CONTRIBUTORS.txt for the list of SwiftNIO project authors
//
// SPDX-License-Identifier: Apache-2.0
//
//===----------------------------------------------------------------------===//

import HTTPTypes
import NIOCore
import NIOEmbedded
import NIOHPACK
import NIOHTTP2
import NIOHTTPTypes
import NIOHTTPTypesHTTP2
import XCTest

/// A handler that keeps track of all reads made on a channel.
private final class InboundRecorder<Frame>: ChannelInboundHandler {
    typealias InboundIn = Frame

    var receivedFrames: [Frame] = []

    func channelRead(context: ChannelHandlerContext, data: NIOAny) {
        self.receivedFrames.append(self.unwrapInboundIn(data))
    }
}

/// A handler that records errors fired down the pipeline via fireErrorCaught.
private final class ErrorRecorder: ChannelInboundHandler {
    // InboundIn is a placeholder; this handler only captures errors.
    typealias InboundIn = ByteBuffer

    var caughtErrors: [Error] = []

    func errorCaught(context: ChannelHandlerContext, error: Error) {
        self.caughtErrors.append(error)
    }
}

private final class OutboundRecorder<Frame>: ChannelOutboundHandler {
    typealias OutboundIn = Frame

    var writtenFrames: [Frame] = []

    func write(context: ChannelHandlerContext, data: NIOAny, promise: EventLoopPromise<Void>?) {
        self.writtenFrames.append(self.unwrapOutboundIn(data))
        context.write(data, promise: promise)
    }
}

extension HTTPField.Name {
    static let xFoo = Self("X-Foo")!
}

extension HTTP2Frame.FramePayload {
    var headers: HPACKHeaders? {
        if case .headers(let headers) = self {
            return headers.headers
        } else {
            return nil
        }
    }

    init(headers: HPACKHeaders) {
        self = .headers(.init(headers: headers))
    }
}

final class NIOHTTPTypesHTTP2Tests: XCTestCase {
    var channel: EmbeddedChannel!

    override func setUp() {
        super.setUp()
        self.channel = EmbeddedChannel()
    }

    override func tearDown() {
        self.channel = nil
        super.tearDown()
    }

    static let request = HTTPRequest(
        method: .get,
        scheme: "https",
        authority: "www.example.com",
        path: "/",
        headerFields: [
            .accept: "*/*",
            .acceptEncoding: "gzip",
            .acceptEncoding: "br",
            .trailer: "X-Foo",
            .cookie: "a=b",
            .cookie: "c=d",
        ]
    )

    static let oldRequest: HPACKHeaders = [
        ":method": "GET",
        ":scheme": "https",
        ":authority": "www.example.com",
        ":path": "/",
        "accept": "*/*",
        "accept-encoding": "gzip",
        "accept-encoding": "br",
        "trailer": "X-Foo",
        "cookie": "a=b",
        "cookie": "c=d",
    ]

    static let response = HTTPResponse(
        status: .ok,
        headerFields: [
            .server: "HTTPServer/1.0",
            .trailer: "X-Foo",
        ]
    )

    static let oldResponse: HPACKHeaders = [
        ":status": "200",
        "server": "HTTPServer/1.0",
        "trailer": "X-Foo",
    ]

    static let trailers: HTTPFields = [.xFoo: "Bar"]

    static let oldTrailers: HPACKHeaders = ["x-foo": "Bar"]

    func testClientHTTP2ToHTTP() throws {
        let recorder = InboundRecorder<HTTPResponsePart>()

        try self.channel.pipeline.syncOperations.addHandlers(HTTP2FramePayloadToHTTPClientCodec(), recorder)

        try self.channel.writeOutbound(HTTPRequestPart.head(Self.request))
        try self.channel.writeOutbound(HTTPRequestPart.end(Self.trailers))
        try self.channel.triggerUserOutboundEvent(NIOHTTP2FramePayloadToHTTPEvent.reset(code: .enhanceYourCalm)).wait()

        XCTAssertEqual(try self.channel.readOutbound(as: HTTP2Frame.FramePayload.self)?.headers, Self.oldRequest)
        XCTAssertEqual(try self.channel.readOutbound(as: HTTP2Frame.FramePayload.self)?.headers, Self.oldTrailers)
        switch try self.channel.readOutbound(as: HTTP2Frame.FramePayload.self) {
        case .rstStream(.enhanceYourCalm):
            break
        default:
            XCTFail("expected reset")
        }

        try self.channel.writeInbound(HTTP2Frame.FramePayload(headers: Self.oldResponse))
        try self.channel.writeInbound(HTTP2Frame.FramePayload(headers: Self.oldTrailers))

        XCTAssertEqual(recorder.receivedFrames[0], .head(Self.response))
        XCTAssertEqual(recorder.receivedFrames[1], .end(Self.trailers))

        XCTAssertTrue(try self.channel.finish().isClean)
    }

    func testServerHTTP2ToHTTP() throws {
        let recorder = InboundRecorder<HTTPRequestPart>()

        try self.channel.pipeline.syncOperations.addHandlers(HTTP2FramePayloadToHTTPServerCodec(), recorder)

        try self.channel.writeInbound(HTTP2Frame.FramePayload(headers: Self.oldRequest))
        try self.channel.writeInbound(HTTP2Frame.FramePayload(headers: Self.oldTrailers))

        XCTAssertEqual(recorder.receivedFrames[0], .head(Self.request))
        XCTAssertEqual(recorder.receivedFrames[1], .end(Self.trailers))

        try self.channel.writeOutbound(HTTPResponsePart.head(Self.response))
        try self.channel.writeOutbound(HTTPResponsePart.end(Self.trailers))
        try self.channel.triggerUserOutboundEvent(NIOHTTP2FramePayloadToHTTPEvent.reset(code: .enhanceYourCalm)).wait()

        XCTAssertEqual(try self.channel.readOutbound(as: HTTP2Frame.FramePayload.self)?.headers, Self.oldResponse)
        XCTAssertEqual(try self.channel.readOutbound(as: HTTP2Frame.FramePayload.self)?.headers, Self.oldTrailers)
        switch try self.channel.readOutbound(as: HTTP2Frame.FramePayload.self) {
        case .rstStream(.enhanceYourCalm):
            break
        default:
            XCTFail("expected reset")
        }

        XCTAssertTrue(try self.channel.finish().isClean)
    }

    func testServerCodecFiresErrorOnUnrecognizedPseudoHeaderInRequest() throws {
        // A HEADERS frame containing ":status"  must be rejected for a
        // request and should result in an error being thrown.
        let malformedHeaders: HPACKHeaders = [
            ":method": "GET",
            ":scheme": "https",
            ":path": "/",
            ":status": "200",
        ]

        let errorRecorder = ErrorRecorder()
        try self.channel.pipeline.syncOperations.addHandlers(HTTP2FramePayloadToHTTPServerCodec(), errorRecorder)
        try self.channel.writeInbound(HTTP2Frame.FramePayload(headers: malformedHeaders))
        XCTAssertNil(try self.channel.readInbound(as: HTTPRequestPart.self))
        XCTAssertEqual(errorRecorder.caughtErrors.count, 1)
        XCTAssertEqual(errorRecorder.caughtErrors.first as? HTTP2TypeConversionError, .unknownPseudoField)
    }

    func testClientCodecFiresErrorOnUnrecognizedPseudoHeaderInResponse() throws {
        // A HEADERS frame containing ":method"  must be rejected for a
        // response and should result in an error being thrown.
        let malformedHeaders: HPACKHeaders = [
            ":status": "200",
            ":method": "GET",
        ]

        let errorRecorder = ErrorRecorder()
        try self.channel.pipeline.syncOperations.addHandlers(HTTP2FramePayloadToHTTPClientCodec(), errorRecorder)

        // The client state machine requires a request to be sent before it will
        // accept a response frame, so prime it with a request head.
        try self.channel.writeOutbound(HTTPRequestPart.head(Self.request))

        try self.channel.writeInbound(HTTP2Frame.FramePayload(headers: malformedHeaders))
        XCTAssertNil(try self.channel.readInbound(as: HTTPResponsePart.self))
        XCTAssertEqual(errorRecorder.caughtErrors.count, 1)
        XCTAssertEqual(errorRecorder.caughtErrors.first as? HTTP2TypeConversionError, .unknownPseudoField)
    }

    func testClientCodecFiresErrorOnEmptyStatusPseudoHeaderInResponse() throws {
        // A HEADERS frame with an empty ":status" must be rejected for a
        // response and should result in an error being thrown, not a crash.
        let malformedHeaders: HPACKHeaders = [":status": ""]

        let errorRecorder = ErrorRecorder()
        try self.channel.pipeline.syncOperations.addHandlers(HTTP2FramePayloadToHTTPClientCodec(), errorRecorder)

        // The client state machine requires a request to be sent before it will
        // accept a response frame, so prime it with a request head.
        try self.channel.writeOutbound(HTTPRequestPart.head(Self.request))

        try self.channel.writeInbound(HTTP2Frame.FramePayload(headers: malformedHeaders))
        XCTAssertNil(try self.channel.readInbound(as: HTTPResponsePart.self))
        XCTAssertEqual(errorRecorder.caughtErrors.count, 1)
        XCTAssertEqual(errorRecorder.caughtErrors.first as? HTTP2TypeConversionError, .invalidStatus)
    }

    func testHTTPRequestInitThrowsOnUnrecognizedPseudoHeader() throws {
        // `HTTP2TypeConversionError.unknownPseudoField` should be thrown if an invalid psuedo header
        // is included in the response.
        let headers: HPACKHeaders = [
            ":method": "GET",
            ":scheme": "https",
            ":path": "/",
            ":status": "200",  // invalid for requests
        ]

        XCTAssertThrowsError(try HTTPRequest(headers)) { error in
            XCTAssertEqual(error as? HTTP2TypeConversionError, .unknownPseudoField)
        }
    }

    func testHTTPResponseInitThrowsOnUnrecognizedPseudoHeader() throws {
        // `HTTP2TypeConversionError.unknownPseudoField` should be thrown if an invalid psuedo header
        // is included in the response.
        let headers: HPACKHeaders = [
            ":status": "200",
            ":method": "GET",  // invalid for responses.
        ]

        XCTAssertThrowsError(try HTTPResponse(headers)) { error in
            XCTAssertEqual(error as? HTTP2TypeConversionError, .unknownPseudoField)
        }
    }

    func testServerCodecSendsAHeadOnlyResponseAsOneHeadersFrameWithEndStream() throws {
        try self.channel.pipeline.syncOperations.addHandler(HTTP2FramePayloadToHTTPServerCodec())

        let headWritten = self.channel.write(HTTPResponsePart.head(Self.response))
        let endWritten = self.channel.write(HTTPResponsePart.end(nil))
        self.channel.flush()

        XCTAssertNoThrow(try headWritten.wait())
        XCTAssertNoThrow(try endWritten.wait())
        let headers = try self.readOutboundHeaders()
        XCTAssertEqual(headers.headers, Self.oldResponse)
        XCTAssertTrue(headers.endStream)
        XCTAssertNil(try self.channel.readOutbound(as: HTTP2Frame.FramePayload.self))
        XCTAssertTrue(try self.channel.finish().isClean)
    }

    func testServerCodecSetsEndStreamOnTheLastDataFrame() throws {
        try self.channel.pipeline.syncOperations.addHandler(HTTP2FramePayloadToHTTPServerCodec())

        self.channel.write(HTTPResponsePart.head(Self.response), promise: nil)
        self.channel.write(HTTPResponsePart.body(ByteBuffer(string: "hello")), promise: nil)
        let endWritten = self.channel.write(HTTPResponsePart.end(nil))
        self.channel.flush()

        XCTAssertNoThrow(try endWritten.wait())
        let headers = try self.readOutboundHeaders()
        XCTAssertEqual(headers.headers, Self.oldResponse)
        XCTAssertFalse(headers.endStream)
        let data = try self.readOutboundData()
        XCTAssertEqual(data.data, .byteBuffer(ByteBuffer(string: "hello")))
        XCTAssertTrue(data.endStream)
        XCTAssertNil(try self.channel.readOutbound(as: HTTP2Frame.FramePayload.self))
        XCTAssertTrue(try self.channel.finish().isClean)
    }

    func testServerCodecEndsTheStreamWithAnEmptyDataFrameWhenTheHeadWasFlushed() throws {
        try self.channel.pipeline.syncOperations.addHandler(HTTP2FramePayloadToHTTPServerCodec())

        try self.channel.writeOutbound(HTTPResponsePart.head(Self.response))
        try self.channel.writeOutbound(HTTPResponsePart.end(nil))

        let headers = try self.readOutboundHeaders()
        XCTAssertEqual(headers.headers, Self.oldResponse)
        XCTAssertFalse(headers.endStream)
        let data = try self.readOutboundData()
        XCTAssertEqual(data.data, .byteBuffer(ByteBuffer()))
        XCTAssertTrue(data.endStream)
        XCTAssertNil(try self.channel.readOutbound(as: HTTP2Frame.FramePayload.self))
        XCTAssertTrue(try self.channel.finish().isClean)
    }

    func testServerCodecSendsTrailersAfterTheHeldHead() throws {
        try self.channel.pipeline.syncOperations.addHandler(HTTP2FramePayloadToHTTPServerCodec())

        self.channel.write(HTTPResponsePart.head(Self.response), promise: nil)
        self.channel.write(HTTPResponsePart.end(Self.trailers), promise: nil)
        self.channel.flush()

        let headers = try self.readOutboundHeaders()
        XCTAssertEqual(headers.headers, Self.oldResponse)
        XCTAssertFalse(headers.endStream)
        let trailers = try self.readOutboundHeaders()
        XCTAssertEqual(trailers.headers, Self.oldTrailers)
        XCTAssertTrue(trailers.endStream)
        XCTAssertNil(try self.channel.readOutbound(as: HTTP2Frame.FramePayload.self))
        XCTAssertTrue(try self.channel.finish().isClean)
    }

    func testServerCodecNeverSetsEndStreamOnAnInformationalHead() throws {
        try self.channel.pipeline.syncOperations.addHandler(HTTP2FramePayloadToHTTPServerCodec())

        self.channel.write(HTTPResponsePart.head(HTTPResponse(status: .earlyHints)), promise: nil)
        self.channel.write(HTTPResponsePart.end(nil), promise: nil)
        self.channel.flush()

        let informational = try self.readOutboundHeaders()
        XCTAssertEqual(informational.headers, [":status": "103"])
        XCTAssertFalse(informational.endStream)
        let data = try self.readOutboundData()
        XCTAssertEqual(data.data, .byteBuffer(ByteBuffer()))
        XCTAssertTrue(data.endStream)
        XCTAssertNil(try self.channel.readOutbound(as: HTTP2Frame.FramePayload.self))
        XCTAssertTrue(try self.channel.finish().isClean)
    }

    func testServerCodecSetsEndStreamOnTheFinalHeadAfterAnInformationalHead() throws {
        try self.channel.pipeline.syncOperations.addHandler(HTTP2FramePayloadToHTTPServerCodec())

        self.channel.write(HTTPResponsePart.head(HTTPResponse(status: .earlyHints)), promise: nil)
        self.channel.write(HTTPResponsePart.head(Self.response), promise: nil)
        self.channel.write(HTTPResponsePart.end(nil), promise: nil)
        self.channel.flush()

        let informational = try self.readOutboundHeaders()
        XCTAssertEqual(informational.headers, [":status": "103"])
        XCTAssertFalse(informational.endStream)
        let headers = try self.readOutboundHeaders()
        XCTAssertEqual(headers.headers, Self.oldResponse)
        XCTAssertTrue(headers.endStream)
        XCTAssertNil(try self.channel.readOutbound(as: HTTP2Frame.FramePayload.self))
        XCTAssertTrue(try self.channel.finish().isClean)
    }

    func testServerCodecWritesTheHeldHeadBeforeAReset() throws {
        try self.channel.pipeline.syncOperations.addHandler(HTTP2FramePayloadToHTTPServerCodec())

        self.channel.write(HTTPResponsePart.head(Self.response), promise: nil)
        try self.channel.triggerUserOutboundEvent(NIOHTTP2FramePayloadToHTTPEvent.reset(code: .cancel)).wait()

        let headers = try self.readOutboundHeaders()
        XCTAssertEqual(headers.headers, Self.oldResponse)
        XCTAssertFalse(headers.endStream)
        switch try self.channel.readOutbound(as: HTTP2Frame.FramePayload.self) {
        case .rstStream(.cancel):
            break
        default:
            XCTFail("expected reset")
        }
        XCTAssertTrue(try self.channel.finish().isClean)
    }

    func testServerCodecKeepsTheHeldHeadWhenAnErrorIsCaught() throws {
        let outboundRecorder = OutboundRecorder<HTTP2Frame.FramePayload>()
        let errorRecorder = ErrorRecorder()
        try self.channel.pipeline.syncOperations.addHandlers(
            outboundRecorder,
            HTTP2FramePayloadToHTTPServerCodec(),
            errorRecorder
        )

        let headWritten = self.channel.write(HTTPResponsePart.head(Self.response))
        self.channel.pipeline.fireErrorCaught(ChannelError.inappropriateOperationForState)

        XCTAssertEqual(errorRecorder.caughtErrors.count, 1)
        XCTAssertEqual(errorRecorder.caughtErrors.first as? ChannelError, .inappropriateOperationForState)
        XCTAssertTrue(outboundRecorder.writtenFrames.isEmpty)

        let endWritten = self.channel.write(HTTPResponsePart.end(nil))
        self.channel.flush()

        XCTAssertNoThrow(try headWritten.wait())
        XCTAssertNoThrow(try endWritten.wait())
        let headers = try self.readOutboundHeaders()
        XCTAssertEqual(headers.headers, Self.oldResponse)
        XCTAssertTrue(headers.endStream)
        XCTAssertNil(try self.channel.readOutbound(as: HTTP2Frame.FramePayload.self))
        XCTAssertTrue(try self.channel.finish().isClean)
    }

    func testServerCodecWritesAHeadHeldAcrossAnErrorOnTheNextFlush() throws {
        let errorRecorder = ErrorRecorder()
        try self.channel.pipeline.syncOperations.addHandlers(HTTP2FramePayloadToHTTPServerCodec(), errorRecorder)

        let headWritten = self.channel.write(HTTPResponsePart.head(Self.response))
        self.channel.pipeline.fireErrorCaught(ChannelError.inappropriateOperationForState)
        self.channel.flush()

        XCTAssertNoThrow(try headWritten.wait())
        XCTAssertEqual(errorRecorder.caughtErrors.count, 1)
        let headers = try self.readOutboundHeaders()
        XCTAssertEqual(headers.headers, Self.oldResponse)
        XCTAssertFalse(headers.endStream)

        try self.channel.writeOutbound(HTTPResponsePart.end(nil))

        let data = try self.readOutboundData()
        XCTAssertEqual(data.data, .byteBuffer(ByteBuffer()))
        XCTAssertTrue(data.endStream)
        XCTAssertNil(try self.channel.readOutbound(as: HTTP2Frame.FramePayload.self))
        XCTAssertTrue(try self.channel.finish().isClean)
    }

    func testServerCodecHoldsOnlyTheMostRecentDataFrame() throws {
        try self.channel.pipeline.syncOperations.addHandler(HTTP2FramePayloadToHTTPServerCodec())

        let headWritten = self.channel.write(HTTPResponsePart.head(Self.response))
        let firstWritten = self.channel.write(HTTPResponsePart.body(ByteBuffer(string: "a")))
        let secondWritten = self.channel.write(HTTPResponsePart.body(ByteBuffer(string: "b")))
        let thirdWritten = self.channel.write(HTTPResponsePart.body(ByteBuffer(string: "c")))
        let endWritten = self.channel.write(HTTPResponsePart.end(nil))
        self.channel.flush()

        for written in [headWritten, firstWritten, secondWritten, thirdWritten, endWritten] {
            XCTAssertNoThrow(try written.wait())
        }
        let headers = try self.readOutboundHeaders()
        XCTAssertEqual(headers.headers, Self.oldResponse)
        XCTAssertFalse(headers.endStream)
        for (body, endStream) in [("a", false), ("b", false), ("c", true)] {
            let data = try self.readOutboundData()
            XCTAssertEqual(data.data, .byteBuffer(ByteBuffer(string: body)))
            XCTAssertEqual(data.endStream, endStream)
        }
        XCTAssertNil(try self.channel.readOutbound(as: HTTP2Frame.FramePayload.self))
        XCTAssertTrue(try self.channel.finish().isClean)
    }

    func testServerCodecWritesTheHeldHeadWhenRemoved() throws {
        let codec = HTTP2FramePayloadToHTTPServerCodec()
        try self.channel.pipeline.syncOperations.addHandler(codec)

        let headWritten = self.channel.write(HTTPResponsePart.head(Self.response))
        try self.channel.pipeline.syncOperations.removeHandler(codec).wait()
        self.channel.flush()

        XCTAssertNoThrow(try headWritten.wait())
        let headers = try self.readOutboundHeaders()
        XCTAssertEqual(headers.headers, Self.oldResponse)
        XCTAssertFalse(headers.endStream)
        XCTAssertNil(try self.channel.readOutbound(as: HTTP2Frame.FramePayload.self))
        XCTAssertTrue(try self.channel.finish().isClean)
    }

    func testServerCodecFailsTheHeldWriteWhenTheChannelCloses() throws {
        try self.channel.pipeline.syncOperations.addHandler(HTTP2FramePayloadToHTTPServerCodec())

        let headWritten = self.channel.write(HTTPResponsePart.head(Self.response))

        XCTAssertTrue(try self.channel.finish().isClean)
        XCTAssertThrowsError(try headWritten.wait()) { error in
            XCTAssertEqual(error as? ChannelError, .ioOnClosedChannel)
        }
    }

    func testClientCodecSendsAHeadOnlyRequestAsOneHeadersFrameWithEndStream() throws {
        try self.channel.pipeline.syncOperations.addHandler(HTTP2FramePayloadToHTTPClientCodec())

        let headWritten = self.channel.write(HTTPRequestPart.head(Self.request))
        let endWritten = self.channel.write(HTTPRequestPart.end(nil))
        self.channel.flush()

        XCTAssertNoThrow(try headWritten.wait())
        XCTAssertNoThrow(try endWritten.wait())
        let headers = try self.readOutboundHeaders()
        XCTAssertEqual(headers.headers, Self.oldRequest)
        XCTAssertTrue(headers.endStream)
        XCTAssertNil(try self.channel.readOutbound(as: HTTP2Frame.FramePayload.self))
        XCTAssertTrue(try self.channel.finish().isClean)
    }

    func testClientCodecEndsTheStreamWithAnEmptyDataFrameWhenTheHeadWasFlushed() throws {
        try self.channel.pipeline.syncOperations.addHandler(HTTP2FramePayloadToHTTPClientCodec())

        let headWritten = self.channel.write(HTTPRequestPart.head(Self.request))
        self.channel.flush()
        XCTAssertNoThrow(try headWritten.wait())
        let endWritten = self.channel.write(HTTPRequestPart.end(nil))
        self.channel.flush()

        XCTAssertNoThrow(try endWritten.wait())
        let headers = try self.readOutboundHeaders()
        XCTAssertEqual(headers.headers, Self.oldRequest)
        XCTAssertFalse(headers.endStream)
        let data = try self.readOutboundData()
        XCTAssertEqual(data.data, .byteBuffer(ByteBuffer()))
        XCTAssertTrue(data.endStream)
        XCTAssertNil(try self.channel.readOutbound(as: HTTP2Frame.FramePayload.self))
        XCTAssertTrue(try self.channel.finish().isClean)
    }

    func testClientCodecSendsTrailersAfterTheHeldHead() throws {
        try self.channel.pipeline.syncOperations.addHandler(HTTP2FramePayloadToHTTPClientCodec())

        let headWritten = self.channel.write(HTTPRequestPart.head(Self.request))
        let endWritten = self.channel.write(HTTPRequestPart.end(Self.trailers))
        self.channel.flush()

        XCTAssertNoThrow(try headWritten.wait())
        XCTAssertNoThrow(try endWritten.wait())
        let headers = try self.readOutboundHeaders()
        XCTAssertEqual(headers.headers, Self.oldRequest)
        XCTAssertFalse(headers.endStream)
        let trailers = try self.readOutboundHeaders()
        XCTAssertEqual(trailers.headers, Self.oldTrailers)
        XCTAssertTrue(trailers.endStream)
        XCTAssertNil(try self.channel.readOutbound(as: HTTP2Frame.FramePayload.self))
        XCTAssertTrue(try self.channel.finish().isClean)
    }

    func testClientCodecSetsEndStreamOnTheLastDataFrame() throws {
        try self.channel.pipeline.syncOperations.addHandler(HTTP2FramePayloadToHTTPClientCodec())

        self.channel.write(HTTPRequestPart.head(Self.request), promise: nil)
        let bodyWritten = self.channel.write(HTTPRequestPart.body(ByteBuffer(string: "hello")))
        let endWritten = self.channel.write(HTTPRequestPart.end(nil))
        self.channel.flush()

        XCTAssertNoThrow(try bodyWritten.wait())
        XCTAssertNoThrow(try endWritten.wait())
        let headers = try self.readOutboundHeaders()
        XCTAssertEqual(headers.headers, Self.oldRequest)
        XCTAssertFalse(headers.endStream)
        let data = try self.readOutboundData()
        XCTAssertEqual(data.data, .byteBuffer(ByteBuffer(string: "hello")))
        XCTAssertTrue(data.endStream)
        XCTAssertNil(try self.channel.readOutbound(as: HTTP2Frame.FramePayload.self))
        XCTAssertTrue(try self.channel.finish().isClean)
    }

    func testClientCodecEndsTheStreamWithAnEmptyDataFrameWhenTheDataWasFlushed() throws {
        try self.channel.pipeline.syncOperations.addHandler(HTTP2FramePayloadToHTTPClientCodec())

        self.channel.write(HTTPRequestPart.head(Self.request), promise: nil)
        let bodyWritten = self.channel.write(HTTPRequestPart.body(ByteBuffer(string: "hello")))
        self.channel.flush()
        XCTAssertNoThrow(try bodyWritten.wait())
        let endWritten = self.channel.write(HTTPRequestPart.end(nil))
        self.channel.flush()

        XCTAssertNoThrow(try endWritten.wait())
        let headers = try self.readOutboundHeaders()
        XCTAssertEqual(headers.headers, Self.oldRequest)
        XCTAssertFalse(headers.endStream)
        let body = try self.readOutboundData()
        XCTAssertEqual(body.data, .byteBuffer(ByteBuffer(string: "hello")))
        XCTAssertFalse(body.endStream)
        let end = try self.readOutboundData()
        XCTAssertEqual(end.data, .byteBuffer(ByteBuffer()))
        XCTAssertTrue(end.endStream)
        XCTAssertNil(try self.channel.readOutbound(as: HTTP2Frame.FramePayload.self))
        XCTAssertTrue(try self.channel.finish().isClean)
    }

    func testClientCodecSendsTrailersAfterTheHeldData() throws {
        try self.channel.pipeline.syncOperations.addHandler(HTTP2FramePayloadToHTTPClientCodec())

        self.channel.write(HTTPRequestPart.head(Self.request), promise: nil)
        let bodyWritten = self.channel.write(HTTPRequestPart.body(ByteBuffer(string: "hello")))
        let endWritten = self.channel.write(HTTPRequestPart.end(Self.trailers))
        self.channel.flush()

        XCTAssertNoThrow(try bodyWritten.wait())
        XCTAssertNoThrow(try endWritten.wait())
        let headers = try self.readOutboundHeaders()
        XCTAssertEqual(headers.headers, Self.oldRequest)
        XCTAssertFalse(headers.endStream)
        let data = try self.readOutboundData()
        XCTAssertEqual(data.data, .byteBuffer(ByteBuffer(string: "hello")))
        XCTAssertFalse(data.endStream)
        let trailers = try self.readOutboundHeaders()
        XCTAssertEqual(trailers.headers, Self.oldTrailers)
        XCTAssertTrue(trailers.endStream)
        XCTAssertNil(try self.channel.readOutbound(as: HTTP2Frame.FramePayload.self))
        XCTAssertTrue(try self.channel.finish().isClean)
    }

    func testClientCodecWritesTheHeldHeadBeforeAReset() throws {
        try self.channel.pipeline.syncOperations.addHandler(HTTP2FramePayloadToHTTPClientCodec())

        let headWritten = self.channel.write(HTTPRequestPart.head(Self.request))
        try self.channel.triggerUserOutboundEvent(NIOHTTP2FramePayloadToHTTPEvent.reset(code: .cancel)).wait()

        XCTAssertNoThrow(try headWritten.wait())
        let headers = try self.readOutboundHeaders()
        XCTAssertEqual(headers.headers, Self.oldRequest)
        XCTAssertFalse(headers.endStream)
        switch try self.channel.readOutbound(as: HTTP2Frame.FramePayload.self) {
        case .rstStream(.cancel):
            break
        default:
            XCTFail("expected reset")
        }
        XCTAssertTrue(try self.channel.finish().isClean)
    }

    func testClientCodecKeepsTheHeldHeadWhenAnErrorIsCaught() throws {
        let outboundRecorder = OutboundRecorder<HTTP2Frame.FramePayload>()
        let errorRecorder = ErrorRecorder()
        try self.channel.pipeline.syncOperations.addHandlers(
            outboundRecorder,
            HTTP2FramePayloadToHTTPClientCodec(),
            errorRecorder
        )

        let headWritten = self.channel.write(HTTPRequestPart.head(Self.request))
        self.channel.pipeline.fireErrorCaught(ChannelError.inappropriateOperationForState)

        XCTAssertEqual(errorRecorder.caughtErrors.count, 1)
        XCTAssertEqual(errorRecorder.caughtErrors.first as? ChannelError, .inappropriateOperationForState)
        XCTAssertTrue(outboundRecorder.writtenFrames.isEmpty)

        let endWritten = self.channel.write(HTTPRequestPart.end(nil))
        self.channel.flush()

        XCTAssertNoThrow(try headWritten.wait())
        XCTAssertNoThrow(try endWritten.wait())
        let headers = try self.readOutboundHeaders()
        XCTAssertEqual(headers.headers, Self.oldRequest)
        XCTAssertTrue(headers.endStream)
        XCTAssertNil(try self.channel.readOutbound(as: HTTP2Frame.FramePayload.self))
        XCTAssertTrue(try self.channel.finish().isClean)
    }

    func testClientCodecWritesAHeadHeldAcrossAnErrorOnTheNextFlush() throws {
        let errorRecorder = ErrorRecorder()
        try self.channel.pipeline.syncOperations.addHandlers(HTTP2FramePayloadToHTTPClientCodec(), errorRecorder)

        let headWritten = self.channel.write(HTTPRequestPart.head(Self.request))
        self.channel.pipeline.fireErrorCaught(ChannelError.inappropriateOperationForState)
        self.channel.flush()

        XCTAssertNoThrow(try headWritten.wait())
        XCTAssertEqual(errorRecorder.caughtErrors.count, 1)
        let headers = try self.readOutboundHeaders()
        XCTAssertEqual(headers.headers, Self.oldRequest)
        XCTAssertFalse(headers.endStream)

        try self.channel.writeOutbound(HTTPRequestPart.end(nil))

        let data = try self.readOutboundData()
        XCTAssertEqual(data.data, .byteBuffer(ByteBuffer()))
        XCTAssertTrue(data.endStream)
        XCTAssertNil(try self.channel.readOutbound(as: HTTP2Frame.FramePayload.self))
        XCTAssertTrue(try self.channel.finish().isClean)
    }

    func testClientCodecHoldsOnlyTheMostRecentDataFrame() throws {
        try self.channel.pipeline.syncOperations.addHandler(HTTP2FramePayloadToHTTPClientCodec())

        let headWritten = self.channel.write(HTTPRequestPart.head(Self.request))
        let firstWritten = self.channel.write(HTTPRequestPart.body(ByteBuffer(string: "a")))
        let secondWritten = self.channel.write(HTTPRequestPart.body(ByteBuffer(string: "b")))
        let thirdWritten = self.channel.write(HTTPRequestPart.body(ByteBuffer(string: "c")))
        let endWritten = self.channel.write(HTTPRequestPart.end(nil))
        self.channel.flush()

        for written in [headWritten, firstWritten, secondWritten, thirdWritten, endWritten] {
            XCTAssertNoThrow(try written.wait())
        }
        let headers = try self.readOutboundHeaders()
        XCTAssertEqual(headers.headers, Self.oldRequest)
        XCTAssertFalse(headers.endStream)
        for (body, endStream) in [("a", false), ("b", false), ("c", true)] {
            let data = try self.readOutboundData()
            XCTAssertEqual(data.data, .byteBuffer(ByteBuffer(string: body)))
            XCTAssertEqual(data.endStream, endStream)
        }
        XCTAssertNil(try self.channel.readOutbound(as: HTTP2Frame.FramePayload.self))
        XCTAssertTrue(try self.channel.finish().isClean)
    }

    func testClientCodecWritesTheHeldHeadWhenRemoved() throws {
        let codec = HTTP2FramePayloadToHTTPClientCodec()
        try self.channel.pipeline.syncOperations.addHandler(codec)

        let headWritten = self.channel.write(HTTPRequestPart.head(Self.request))
        try self.channel.pipeline.syncOperations.removeHandler(codec).wait()
        self.channel.flush()

        XCTAssertNoThrow(try headWritten.wait())
        let headers = try self.readOutboundHeaders()
        XCTAssertEqual(headers.headers, Self.oldRequest)
        XCTAssertFalse(headers.endStream)
        XCTAssertNil(try self.channel.readOutbound(as: HTTP2Frame.FramePayload.self))
        XCTAssertTrue(try self.channel.finish().isClean)
    }

    func testClientCodecFailsTheHeldWriteWhenTheChannelCloses() throws {
        try self.channel.pipeline.syncOperations.addHandler(HTTP2FramePayloadToHTTPClientCodec())

        let headWritten = self.channel.write(HTTPRequestPart.head(Self.request))

        XCTAssertTrue(try self.channel.finish().isClean)
        XCTAssertThrowsError(try headWritten.wait()) { error in
            XCTAssertEqual(error as? ChannelError, .ioOnClosedChannel)
        }
    }

    private func readOutboundHeaders() throws -> HTTP2Frame.FramePayload.Headers {
        guard case .headers(let headers) = try self.channel.readOutbound(as: HTTP2Frame.FramePayload.self) else {
            XCTFail("expected a HEADERS frame")
            throw ChannelError.inappropriateOperationForState
        }
        return headers
    }

    private func readOutboundData() throws -> HTTP2Frame.FramePayload.Data {
        guard case .data(let data) = try self.channel.readOutbound(as: HTTP2Frame.FramePayload.self) else {
            XCTFail("expected a DATA frame")
            throw ChannelError.inappropriateOperationForState
        }
        return data
    }
}
