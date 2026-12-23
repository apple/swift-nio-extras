# ``NIOHTTPResponsiveness``

Serve HTTP network responsiveness test endpoints in SwiftNIO.

## Overview

``NIOHTTPResponsiveness`` provides channel handlers and configuration types for running HTTP responsiveness (RPM) server endpoints on top of `NIOHTTPTypes`.

Add ``SimpleResponsivenessRequestMux`` to an HTTP channel pipeline to route responsiveness configuration, download, upload, and drip requests automatically. You can also use ``HTTPDrippingDownloadHandler`` and ``HTTPReceiveDiscardHandler`` directly in custom server pipelines.

## Topics

### Request routing and configuration

Route responsiveness test endpoints and describe their URLs.

- ``SimpleResponsivenessRequestMux``
- ``ResponsivenessConfig``
- ``ResponsivenessConfigURLs``

### Workload handlers

Stream download data or discard uploaded payloads directly.

- ``HTTPDrippingDownloadHandler``
- ``HTTPReceiveDiscardHandler``
