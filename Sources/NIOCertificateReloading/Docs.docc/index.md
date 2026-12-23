# ``NIOCertificateReloading``

Reload TLS certificates and private keys in SwiftNIO servers and clients without restarting.

## Overview

``NIOCertificateReloading`` lets long-running SwiftNIO services rotate TLS certificates and private keys dynamically while continuing to accept and establish connections.

Use ``TimedCertificateReloader`` to reload a certificate chain and private key from disk or memory on a fixed interval, or implement ``CertificateReloader`` to supply your own reloading strategy. Attach a reloader to a `NIOSSL` TLS configuration using the ``NIOSSL/TLSConfiguration`` convenience methods (`makeServerConfiguration(certificateReloader:)`, `makeServerConfigurationWithMTLS(certificateReloader:trustRoots:)`, `makeClientConfiguration(certificateReloader:)`, or `setCertificateReloader(_:)`).

## Topics

### Certificate reloaders

- ``TimedCertificateReloader``
- ``CertificateReloader``

### TLS configuration

- ``NIOSSL/TLSConfiguration``
