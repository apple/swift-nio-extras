# ``NIOHTTPTypes``

Represent streaming HTTP requests and responses using Swift HTTP Types in SwiftNIO.

## Overview

``NIOHTTPTypes`` defines version-independent streaming HTTP message types that pair `HTTPTypes` (`HTTPRequest`, `HTTPResponse`, and `HTTPFields`) with SwiftNIO’s `ByteBuffer`.

Use ``HTTPRequestPart`` and ``HTTPResponsePart`` in channel pipelines alongside `NIOHTTPTypesHTTP1` or `NIOHTTPTypesHTTP2` to write protocol-agnostic HTTP handlers that work with both HTTP/1.1 and HTTP/2.

## Topics

### Streaming message parts

- ``HTTPRequestPart``
- ``HTTPResponsePart``
