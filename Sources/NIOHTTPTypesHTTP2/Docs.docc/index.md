# ``NIOHTTPTypesHTTP2``

Translate between NIOHTTP2 frame payloads and Swift HTTP Types in SwiftNIO channel pipelines.

## Overview

``NIOHTTPTypesHTTP2`` bridges `NIOHTTP2` and `NIOHTTPTypes`, letting you use version-independent `HTTPRequestPart` and `HTTPResponsePart` values on top of HTTP/2 stream channels.

In addition to the stream codecs, this module extends `NIOHPACK` and `HTTPTypes` types (`HPACKHeaders`, `HPACKIndexing`, `HTTPRequest`, `HTTPResponse`, `HTTPFields`, and `HTTPField.DynamicTableIndexingStrategy`) with initializers to convert directly between representations.

## Topics

### HTTP/2 to HTTP Types codecs

Convert inbound and outbound HTTP/2 frame payloads into `NIOHTTPTypes` parts.

- ``HTTP2FramePayloadToHTTPServerCodec``
- ``HTTP2FramePayloadToHTTPClientCodec``
- ``NIOHTTP2FramePayloadToHTTPEvent``
