# ``NIOExtras``

Build and debug SwiftNIO applications with framing codecs, packet capture, and pipeline helpers.

## Overview

`NIOExtras` provides utilities for building and debugging SwiftNIO applications, including packet capture, channel pipeline event logging, common frame decoders, and pipeline helpers.

Debugging tools include `ChannelHandler` types that log inbound and outbound channel pipeline events, as well as a handler that writes traffic in packet capture (`.pcap`) format.

Encoding and decoding helpers handle fixed-length frames, newline-terminated frames, length-prefixed frames, and frames defined by a `Content-Length` header.

To simplify server shutdown, ``ServerQuiescingHelper`` tracks all child channels accepted by a server channel. For request-response flows, ``RequestResponseHandler`` pairs each outbound request and promise with its expected inbound response.

## Topics

### Debugging aids

- ``DebugInboundEventsHandler``
- ``DebugOutboundEventsHandler``
- ``NIOWritePCAPHandler``
- ``NIOPCAPRingBuffer``

### Encoding and decoding

- ``FixedLengthFrameDecoder``
- ``NIOJSONRPCFraming``
- ``LengthFieldBasedFrameDecoder``
- ``NIOLengthFieldBasedFrameDecoderError``
- ``LengthFieldPrepender``
- ``LengthFieldPrependerError``
- ``LineBasedFrameDecoder``
- ``NIOExtrasErrors``
- ``NIOExtrasError``

### Channel pipeline aids

- ``ServerQuiescingHelper``
- ``RequestResponseHandler``
- ``NIORequestIsolatedResponseHandler``
- ``NIORequestResponseWithIDHandler``
- ``NIORequestIsolatedResponseWithIDHandler``
- ``NIORequestIdentifiable``
- ``NIOHTTP1ProxyConnectHandler``

### Data types

- ``NIOLengthFieldBitLength``
