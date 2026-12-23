# ``NIOHTTPTypesHTTP1``

Translate between NIOHTTP1 and Swift HTTP Types in SwiftNIO channel pipelines.

## Overview

``NIOHTTPTypesHTTP1`` bridges `NIOHTTP1` and `NIOHTTPTypes`, letting you use version-independent `HTTPRequestPart` and `HTTPResponsePart` values on top of an HTTP/1.1 channel pipeline — or adapt `NIOHTTPTypes` handlers to interoperate with existing `NIOHTTP1` handlers.

In addition to the pipeline codecs, this module extends `NIOHTTP1` and `HTTPTypes` types (`HTTPRequestHead`, `HTTPResponseHead`, `HTTPHeaders`, `HTTPMethod`, `HTTPRequest`, `HTTPResponse`, `HTTPFields`, and `HTTPRequest.Method`) with initializers to convert directly between representations.

## Topics

### HTTP/1.1 to HTTP Types codecs

Convert inbound and outbound `NIOHTTP1` parts into `NIOHTTPTypes` parts.

- ``HTTP1ToHTTPServerCodec``
- ``HTTP1ToHTTPClientCodec``

### HTTP Types to HTTP/1.1 codecs

Convert inbound and outbound `NIOHTTPTypes` parts into `NIOHTTP1` parts.

- ``HTTPToHTTP1ServerCodec``
- ``HTTPToHTTP1ClientCodec``

### Errors

- ``HTTP1TypeConversionError``
