# ``NIOCertificateHelpers``

Validate NIOSSL certificate chains using Swift Certificates verifiers.

## Overview

``NIOCertificateHelpers`` bridges `NIOSSL` and `X509` (from `swift-certificates`), letting you run an `X509` `Verifier` and its `VerifierPolicy` inside a `NIOSSL` custom verification callback.

## Topics

### Certificate verification

- ``X509/Verifier``
