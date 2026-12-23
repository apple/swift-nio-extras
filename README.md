# NIOExtras

Add utility channel handlers, framing codecs, and protocol helpers to SwiftNIO applications.

NIOExtras collects code that is related to SwiftNIO without belonging in the core package, and incubates APIs for tasks that are possible with core NIO but cumbersome today.

Good contributions to NIOExtras include:

- A commonly used protocol encoder/decoder pair (“codec”) that is too small to need its own repository.
- A helper that simplifies a task that is harder than necessary with core NIO.

## Code quality and stability

All code goes through code review, just like in the other SwiftNIO repositories.

`swift-nio-extras` is part of the SwiftNIO 2 family of repositories and depends on:

- [`swift-nio`](https://github.com/apple/swift-nio) 2.30.0 or newer.
- Swift 6.1 or newer.
- `zlib` and its development headers installed on the system (available on almost any UNIX system with a compiler toolchain).

To depend on `swift-nio-extras`, add the following entry to `dependencies` in your `Package.swift`:

```swift
.package(url: "https://github.com/apple/swift-nio-extras.git", from: "1.0.0"),
```

### Support for older Swift versions

Recent versions of SwiftNIO Extras support Swift 6.1 and newer. The following table lists the minimum Swift version for each release:

SwiftNIO Extras     | Minimum Swift version
--------------------|----------------------
`1.0.0 ..< 1.10.0`  | 5.0
`1.10.0 ..< 1.11.0` | 5.2
`1.11.0 ..< 1.14.0` | 5.4
`1.14.0 ..< 1.19.0` | 5.5.2
`1.19.0 ..< 1.20.0` | 5.6
`1.20.0 ..< 1.23.0` | 5.7.1
`1.23.0 ..< 1.27.0` | 5.8
`1.27.0 ..< 1.30.0` | 5.10
`1.30.0 ..< 1.34.0` | 6.0
`1.34.0 ..<`        | 6.1

Find the `swift-nio-extras` version for the SwiftNIO 1 family on the [`nio-extras-0.1`](https://github.com/apple/swift-nio-extras/tree/nio-extras-0.1) branch (requires Swift 4.1 or newer).

## Contents

- [`QuiescingHelper`](Sources/NIOExtras/QuiescingHelper.swift): Helps quiesce a server by notifying your code when all previously open connections close.
- [`LineBasedFrameDecoder`](Sources/NIOExtras/LineBasedFrameDecoder.swift): Splits incoming `ByteBuffer` values on line endings.
- [`FixedLengthFrameDecoder`](Sources/NIOExtras/FixedLengthFrameDecoder.swift): Splits incoming `ByteBuffer` values into fixed-size chunks.
- [`LengthFieldBasedFrameDecoder`](Sources/NIOExtras/LengthFieldBasedFrameDecoder.swift): Splits incoming `ByteBuffer` values using a byte count from a fixed-length header in the buffer.
- [`LengthFieldPrepender`](Sources/NIOExtras/LengthFieldPrepender.swift): Prepends the byte count to outgoing `ByteBuffer` values as a fixed-length header. Pairs with `LengthFieldBasedFrameDecoder`.
- [`RequestResponseHandler`](Sources/NIOExtras/RequestResponseHandler.swift): Matches each outbound request and promise with its corresponding inbound response.
- [`HTTPResponseCompressor`](Sources/NIOHTTPCompression/HTTPResponseCompressor.swift): Compresses the body of every HTTP/1 response message.
- [`DebugInboundEventsHandler`](Sources/NIOExtras/DebugInboundEventsHandler.swift): Logs all inbound events traveling through the `ChannelPipeline`.
- [`DebugOutboundEventsHandler`](Sources/NIOExtras/DebugOutboundEventsHandler.swift): Logs all outbound events traveling through the `ChannelPipeline`.
- [`WritePCAPHandler`](Sources/NIOExtras/WritePCAPHandler.swift): Writes `ChannelPipeline` traffic to a `.pcap` file for inspection with Wireshark or `tcpdump`.
- [`HTTP1ToHTTPClientCodec`](Sources/NIOHTTPTypesHTTP1/HTTP1ToHTTPCodec.swift): Translates HTTP/1 messages into shared HTTP types on the client side.
- [`HTTP1ToHTTPServerCodec`](Sources/NIOHTTPTypesHTTP1/HTTP1ToHTTPCodec.swift): Translates HTTP/1 messages into shared HTTP types on the server side.
- [`HTTPToHTTP1ClientCodec`](Sources/NIOHTTPTypesHTTP1/HTTPToHTTP1Codec.swift): Translates shared HTTP types into HTTP/1 messages on the client side for compatibility with existing HTTP/1 handlers.
- [`HTTPToHTTP1ServerCodec`](Sources/NIOHTTPTypesHTTP1/HTTPToHTTP1Codec.swift): Translates shared HTTP types into HTTP/1 messages on the server side for compatibility with existing HTTP/1 handlers.
- [`HTTP2FramePayloadToHTTPClientCodec`](Sources/NIOHTTPTypesHTTP2/HTTP2ToHTTPCodec.swift): Translates HTTP/2 frames into shared HTTP types on the client side.
- [`HTTP2FramePayloadToHTTPServerCodec`](Sources/NIOHTTPTypesHTTP2/HTTP2ToHTTPCodec.swift): Translates HTTP/2 frames into shared HTTP types on the server side.
- [`HTTPResumableUploadHandler`](Sources/NIOResumableUpload/HTTPResumableUploadHandler.swift): Translates HTTP resumable uploads into standard uploads.
- [`HTTPDrippingDownloadHandler`](Sources/NIOHTTPResponsiveness/HTTPDrippingDownloadHandler.swift): Sends a configurable stream of zero bytes to a client.
- [`HTTPReceiveDiscardHandler`](Sources/NIOHTTPResponsiveness/HTTPReceiveDiscardHandler.swift): Receives arbitrary bytes from a client and discards them.
