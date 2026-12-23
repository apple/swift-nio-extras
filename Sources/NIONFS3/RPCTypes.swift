//===----------------------------------------------------------------------===//
//
// This source file is part of the SwiftNIO open source project
//
// Copyright (c) 2021-2023 Apple Inc. and the SwiftNIO project authors
// Licensed under Apache License v2.0
//
// See LICENSE.txt for license information
// See CONTRIBUTORS.txt for the list of SwiftNIO project authors
//
// SPDX-License-Identifier: Apache-2.0
//
//===----------------------------------------------------------------------===//

import NIOCore

/// The 4-byte record-marking fragment header preceding an ONC RPC message over TCP.
public struct RPCFragmentHeader: Hashable & Sendable {
    /// The byte length of the fragment payload.
    public var length: UInt32

    /// A Boolean value that indicates whether this fragment is the final fragment of the record.
    public var last: Bool

    /// Creates a fragment header with the given payload length and final-fragment flag.
    public init(length: UInt32, last: Bool) {
        self.length = length
        self.last = last
    }

    /// Creates a fragment header by decoding a 32-bit wire header value.
    public init(rawValue: UInt32) {
        let last = rawValue & (1 << 31) == 0 ? false : true
        let length = rawValue & (UInt32.max ^ (1 << 31))

        self = .init(length: length, last: last)
    }

    /// The 32-bit wire representation combining the last-fragment bit and payload length.
    public var rawValue: UInt32 {
        var rawValue = self.length
        rawValue |= ((self.last ? 1 : 0) << 31)
        return rawValue
    }
}

/// The direction of an ONC RPC message.
public enum RPCMessageType: UInt32, Hashable & Sendable {
    /// A client-to-server procedure call.
    case call = 0
    /// A server-to-client procedure reply.
    case reply = 1
}

/// An ONC RPC message envelope.
///
/// Corresponds to `rpc_msg` in [RFC 5531, Section 9](https://www.rfc-editor.org/rfc/rfc5531#section-9).
public enum RPCMessage: Hashable & Sendable {
    /// A procedure call header.
    case call(RPCCall)
    /// A procedure reply header.
    case reply(RPCReply)

    var xid: UInt32 {
        get {
            switch self {
            case .call(let call):
                return call.xid
            case .reply(let reply):
                return reply.xid
            }
        }
        set {
            switch self {
            case .call(var call):
                call.xid = newValue
                self = .call(call)
            case .reply(var reply):
                reply.xid = newValue
                self = .reply(reply)
            }
        }
    }
}

/// An ONC RPC call header.
///
/// Corresponds to `call_body` in [RFC 5531, Section 9](https://www.rfc-editor.org/rfc/rfc5531#section-9).
public struct RPCCall: Hashable & Sendable {
    /// Creates an RPC call header.
    public init(
        xid: UInt32,
        rpcVersion: UInt32,
        program: UInt32,
        programVersion: UInt32,
        procedure: UInt32,
        credentials: RPCCredentials,
        verifier: RPCOpaqueAuth
    ) {
        self.xid = xid
        self.rpcVersion = rpcVersion
        self.program = program
        self.programVersion = programVersion
        self.procedure = procedure
        self.credentials = credentials
        self.verifier = verifier
    }

    /// The transaction identifier matching a call to its reply.
    public var xid: UInt32
    /// The ONC RPC protocol version, which must be 2.
    public var rpcVersion: UInt32  // must be 2
    /// The remote program number.
    public var program: UInt32
    /// The remote program version number.
    public var programVersion: UInt32
    /// The procedure number within the remote program.
    public var procedure: UInt32
    /// The caller’s authentication credentials.
    public var credentials: RPCCredentials
    /// The caller’s authentication verifier.
    public var verifier: RPCOpaqueAuth
}

extension RPCCall {
    /// The combined program and procedure identifier for this call.
    public var programAndProcedure: RPCNFS3ProcedureID {
        get {
            RPCNFS3ProcedureID(program: self.program, procedure: self.procedure)
        }
        set {
            self.program = newValue.program
            self.procedure = newValue.procedure
        }
    }
}

/// The acceptance or rejection status of an ONC RPC reply.
public enum RPCReplyStatus: Hashable & Sendable {
    /// The server accepted the RPC call.
    case messageAccepted(RPCAcceptedReply)
    /// The server rejected the RPC call.
    case messageDenied(RPCRejectedReply)
}

/// An ONC RPC reply header.
public struct RPCReply: Hashable & Sendable {
    /// The transaction identifier matching the originating call.
    public var xid: UInt32
    /// The acceptance or rejection outcome of the call.
    public var status: RPCReplyStatus

    /// Creates an RPC reply header.
    public init(xid: UInt32, status: RPCReplyStatus) {
        self.xid = xid
        self.status = status
    }
}

/// The execution status of an accepted ONC RPC call.
public enum RPCAcceptedReplyStatus: Hashable & Sendable {
    /// The remote procedure executed successfully.
    case success
    /// The requested program isn’t available on the server.
    case programUnavailable
    /// The requested program version isn’t supported.
    ///
    /// The `low` and `high` associated values give the inclusive range of supported versions.
    case programMismatch(low: UInt32, high: UInt32)
    /// The requested procedure isn’t available in the program.
    case procedureUnavailable
    /// The server couldn’t decode the procedure arguments.
    case garbageArguments
    /// The server encountered an internal system error.
    case systemError
}

/// Opaque authentication data carried in ONC RPC verifiers.
public struct RPCOpaqueAuth: Hashable & Sendable {
    /// The authentication flavor.
    public var flavor: RPCAuthFlavor
    /// Optional flavor-specific opaque bytes.
    public var opaque: ByteBuffer? = nil

    /// Creates an opaque authentication value.
    public init(flavor: RPCAuthFlavor, opaque: ByteBuffer? = nil) {
        self.flavor = flavor
        self.opaque = opaque
    }
}

/// The body of an accepted ONC RPC reply.
public struct RPCAcceptedReply: Hashable & Sendable {
    /// The server’s authentication verifier.
    public var verifier: RPCOpaqueAuth
    /// The execution status of the procedure call.
    public var status: RPCAcceptedReplyStatus

    /// Creates an accepted RPC reply.
    public init(verifier: RPCOpaqueAuth, status: RPCAcceptedReplyStatus) {
        self.verifier = verifier
        self.status = status
    }
}

/// Authentication error codes returned in rejected ONC RPC replies.
public enum RPCAuthStatus: UInt32, Hashable & Sendable {
    case ok = 0  // success
    case badCredentials = 1  // bad credential (seal broken)
    case rejectedCredentials = 2  // client must begin new session
    case badVerifier = 3  // bad verifier (seal broken)
    case rejectedVerifier = 4  // verifier expired or replayed
    case rejectedForSecurityReasons = 5  // rejected for security reasons
    case invalidResponseVerifier = 6  // bogus response verifier
    case failedForUnknownReason = 7  // reason unknown
    case kerberosError = 8  // kerberos generic error
    case credentialExpired = 9  // time of credential expired
    case ticketFileProblem = 10  // problem with ticket file
    case cannotDecodeAuthenticator = 11  // can't decode authenticator
    case illegalNetworkAddressInTicket = 12  // wrong net address in ticket
    case noCredentialsForUser = 13  // no credentials for user
    case problemWithGSSContext = 14  // problem with context
}

/// The reason an ONC RPC call was rejected by the server.
public enum RPCRejectedReply: Hashable & Sendable {
    /// The client’s RPC protocol version isn’t supported.
    ///
    /// The `low` and `high` associated values give the inclusive range of supported versions.
    case rpcMismatch(low: UInt32, high: UInt32)
    /// The server rejected the caller’s authentication credentials or verifier.
    case authError(RPCAuthStatus)
}

/// Errors thrown while decoding ONC RPC framing and headers.
public enum RPCErrors: Error {
    case unknownType(UInt32)
    case tooLong(RPCFragmentHeader, xid: UInt32, messageType: UInt32)
    case fragementHeaderLengthTooShort(UInt32)
    case unknownVerifier(UInt32)
    case unknownVersion(UInt32)
    case invalidAuthFlavor(UInt32)
    case illegalReplyStatus(UInt32)
    case illegalReplyAcceptanceStatus(UInt32)
    case illegalReplyRejectionStatus(UInt32)
    case illegalAuthStatus(UInt32)
}

/// Raw authentication credentials sent in an ONC RPC call header.
public struct RPCCredentials: Hashable & Sendable {
    internal var flavor: UInt32
    internal var length: UInt32
    internal var otherBytes: ByteBuffer

    /// Creates RPC credentials with the given flavor, byte length, and opaque payload.
    public init(flavor: UInt32, length: UInt32, otherBytes: ByteBuffer) {
        self.flavor = flavor
        self.length = length
        self.otherBytes = otherBytes
    }
}

/// Authentication flavors defined by ONC RPC.
///
/// See [RFC 5531, Section 8.2](https://www.rfc-editor.org/rfc/rfc5531#section-8.2).
public enum RPCAuthFlavor: UInt32, Hashable & Sendable {
    /// No authentication.
    ///
    /// Corresponds to `AUTH_NONE` in RFC 5531.
    case noAuth = 0
    /// UNIX or system authentication.
    ///
    /// Corresponds to `AUTH_SYS` in RFC 5531.
    case system = 1
    /// Short-hand authentication.
    ///
    /// Corresponds to `AUTH_SHORT` in RFC 5531.
    case short = 2
    /// Diffie-Hellman authentication.
    ///
    /// Corresponds to `AUTH_DH` in RFC 5531.
    case dh = 3
    /// Generic Security Services authentication.
    ///
    /// Corresponds to `RPCSEC_GSS` in RFC 5531.
    case rpcSecGSS = 6

    /// An alias for UNIX system authentication.
    ///
    /// Equivalent to ``system`` (`AUTH_UNIX`).
    public static let unix: Self = .system
}
