//===----------------------------------------------------------------------===//
//
// This source file is part of the SwiftNIO open source project
//
// Copyright (c) 2025 Apple Inc. and the SwiftNIO project authors
// Licensed under Apache License v2.0
//
// See LICENSE.txt for license information
// See CONTRIBUTORS.txt for the list of SwiftNIO project authors
//
// SPDX-License-Identifier: Apache-2.0
//
//===----------------------------------------------------------------------===//

import NIOCore
import NIOSSL

/// A protocol that defines a certificate reloader.
///
/// A certificate reloader is a service that can provide you with updated versions of a certificate and private key pair, in
/// the form of a `NIOSSLContextConfigurationOverride`, which will be used when performing a TLS handshake in NIO.
/// Each implementation can choose how to observe for changes, but they all require an ``sslContextConfigurationOverride``
/// to be exposed.
public protocol CertificateReloader: Sendable {
    /// A `NIOSSLContextConfigurationOverride` that will be used as part of the NIO application's TLS configuration.
    /// Its certificate and private key will be kept up-to-date via whatever mechanism the specific ``CertificateReloader``
    /// implementation provides.
    var sslContextConfigurationOverride: NIOSSLContextConfigurationOverride { get }
}

extension TLSConfiguration {
    /// Errors thrown when creating a TLS configuration with a certificate reloader.
    public struct CertificateReloaderError: Error, Hashable, CustomStringConvertible {
        private enum _Backing: CustomStringConvertible {
            case missingCertificateChain
            case missingPrivateKey

            var description: String {
                switch self {
                case .missingCertificateChain:
                    return "Missing certificate chain"
                case .missingPrivateKey:
                    return "Missing private key"
                }
            }
        }

        private let _backing: _Backing

        private init(backing: _Backing) {
            self._backing = backing
        }

        public var description: String {
            self._backing.description
        }

        /// The certificate reloader couldn't provide a certificate chain for this configuration.
        public static var missingCertificateChain: Self { .init(backing: .missingCertificateChain) }

        /// The certificate reloader couldn't provide a private key for this configuration.
        public static var missingPrivateKey: Self { .init(backing: .missingPrivateKey) }
    }

    /// Creates a server-side TLS configuration with certificate reloading enabled.
    ///
    /// - Parameter certificateReloader: A ``CertificateReloader`` to watch for certificate and key
    ///   pair updates.
    /// - Returns: A ``NIOSSL/TLSConfiguration`` for server-side contexts that reloads the
    ///   certificate and key used in its TLS handshake.
    /// - Throws: ``CertificateReloaderError`` if the reloader doesn't have a certificate chain or
    ///   private key available — for example, if it hasn't completed an initial load yet or
    ///   couldn't load them from the configured sources.
    public static func makeServerConfiguration(
        certificateReloader: some CertificateReloader
    ) throws -> Self {
        let override = certificateReloader.sslContextConfigurationOverride

        guard let certificateChain = override.certificateChain else {
            throw CertificateReloaderError.missingCertificateChain
        }

        guard let privateKey = override.privateKey else {
            throw CertificateReloaderError.missingPrivateKey
        }

        var configuration = Self.makeServerConfiguration(
            certificateChain: certificateChain,
            privateKey: privateKey
        )
        configuration.setCertificateReloader(certificateReloader)
        return configuration
    }

    /// Creates a server-side mTLS configuration with certificate reloading and client certificate validation enabled.
    ///
    /// For servers that don't need mTLS, use ``TLSConfiguration/makeServerConfiguration(certificateReloader:)``.
    /// Similar to ``TLSConfiguration/makeServerConfiguration(certificateReloader:)``, this method
    /// requires `trustRoots` to validate peer certificates and sets `certificateVerification` to
    /// `noHostnameVerification`, enabling verification without hostname checking (which can't
    /// succeed on the server side).
    ///
    /// - Parameters:
    ///   - certificateReloader: A ``CertificateReloader`` to watch for certificate and key pair
    ///     updates.
    ///   - trustRoots: The trust roots used to validate client certificates.
    /// - Returns: A ``NIOSSL/TLSConfiguration`` for server-side contexts that reloads the
    ///   certificate and key used in its TLS handshake.
    /// - Throws: ``CertificateReloaderError`` if the reloader doesn't have a certificate chain or
    ///   private key available — for example, if it hasn't completed an initial load yet or
    ///   couldn't load them from the configured sources.
    public static func makeServerConfigurationWithMTLS(
        certificateReloader: some CertificateReloader,
        trustRoots: NIOSSLTrustRoots
    ) throws -> Self {
        let override = certificateReloader.sslContextConfigurationOverride

        guard let certificateChain = override.certificateChain else {
            throw CertificateReloaderError.missingCertificateChain
        }

        guard let privateKey = override.privateKey else {
            throw CertificateReloaderError.missingPrivateKey
        }

        var configuration = Self.makeServerConfigurationWithMTLS(
            certificateChain: certificateChain,
            privateKey: privateKey,
            trustRoots: trustRoots
        )
        configuration.setCertificateReloader(certificateReloader)
        return configuration
    }

    /// Creates a client-side TLS configuration with certificate reloading enabled.
    ///
    /// - Parameter certificateReloader: A ``CertificateReloader`` to watch for certificate and key
    ///   pair updates.
    /// - Returns: A ``NIOSSL/TLSConfiguration`` for client-side contexts that reloads the
    ///   certificate and key used in its TLS handshake.
    /// - Throws: ``CertificateReloaderError`` if the reloader doesn't have a certificate chain or
    ///   private key available — for example, if it hasn't completed an initial load yet or
    ///   couldn't load them from the configured sources.
    public static func makeClientConfiguration(
        certificateReloader: some CertificateReloader
    ) throws -> Self {
        let override = certificateReloader.sslContextConfigurationOverride

        guard let certificateChain = override.certificateChain else {
            throw CertificateReloaderError.missingCertificateChain
        }

        guard let privateKey = override.privateKey else {
            throw CertificateReloaderError.missingPrivateKey
        }

        var configuration = Self.makeClientConfiguration()
        configuration.certificateChain = certificateChain
        configuration.privateKey = privateKey
        configuration.setCertificateReloader(certificateReloader)
        return configuration
    }

    /// Configures a certificate reloader to observe updates for the certificate and private key pair.
    ///
    /// - Parameter reloader: A ``CertificateReloader`` to watch for certificate and key pair updates.
    public mutating func setCertificateReloader(_ reloader: some CertificateReloader) {
        self.sslContextCallback = { _, promise in
            promise.succeed(reloader.sslContextConfigurationOverride)
        }
    }
}
