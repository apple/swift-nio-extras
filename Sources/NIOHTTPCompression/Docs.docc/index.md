# ``NIOHTTPCompression``

Compress and decompress HTTP payloads automatically in SwiftNIO pipelines.

## Overview

Add these channel handlers to your pipeline to compress and decompress HTTP data automatically.

The handlers set and respect the `Content-Encoding`, `Content-Length`, and `Accept-Encoding` HTTP headers.

Compression works best when you write enough data between flushes. Because compression and decompression run on the event loop thread, heavy workloads can affect event loop latency.

## Topics

### Client channel handlers

- ``NIOHTTPRequestCompressor``
- ``NIOHTTPResponseDecompressor``

### Server channel handlers
- ``NIOHTTPRequestDecompressor``
- ``HTTPResponseCompressor``

### Compression methods

- ``NIOCompression``
- ``NIOHTTPDecompression``
