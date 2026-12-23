# ``NIOResumableUpload``

Support resumable HTTP uploads on SwiftNIO servers.

## Overview

``NIOResumableUpload`` implements server-side support for the HTTP Resumable Uploads protocol on top of `NIOHTTPTypes`.

Create a single shared ``HTTPResumableUploadContext`` to track in-progress uploads across connections, then add ``HTTPResumableUploadHandler`` to each incoming HTTP channel pipeline. The handler intercepts resumable upload requests, reassembles resumed transfers onto a child channel that behaves like a standard HTTP request, and passes non-resumable HTTP traffic through transparently.

## Topics

### Resumable upload handling

- ``HTTPResumableUploadHandler``
- ``HTTPResumableUploadContext``
