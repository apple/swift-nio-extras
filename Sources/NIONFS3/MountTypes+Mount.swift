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

// MARK: - Mount

/// A Mount version 3 mount call requesting a file handle for an exported directory path.
///
/// Corresponds to the `MOUNTPROC3_MNT` procedure in [RFC 1813, Appendix I](https://www.rfc-editor.org/rfc/rfc1813#appendix-I).
public struct MountCallMount: Hashable & Sendable {
    /// Creates a mount call for the given directory path.
    public init(dirPath: String) {
        self.dirPath = dirPath
    }

    /// The exported directory path to mount.
    public var dirPath: String
}

/// A Mount version 3 mount reply containing the root file handle or an error status.
///
/// Corresponds to the `MOUNTPROC3_MNT` reply in [RFC 1813, Appendix I](https://www.rfc-editor.org/rfc/rfc1813#appendix-I).
public struct MountReplyMount: Hashable & Sendable {
    /// Creates a mount reply with the given result.
    public init(result: NFS3Result<MountReplyMount.Okay, NFS3Nothing>) {
        self.result = result
    }

    /// The payload of a successful mount reply.
    public struct Okay: Hashable & Sendable {
        /// Creates a successful mount payload.
        public init(fileHandle: NFS3FileHandle, authFlavors: [RPCAuthFlavor] = [.unix]) {
            self.fileHandle = fileHandle
            self.authFlavors = authFlavors
        }

        /// The root file handle for the mounted directory.
        public var fileHandle: NFS3FileHandle

        /// The RPC authentication flavors supported for the mounted export.
        public var authFlavors: [RPCAuthFlavor] = [.unix]
    }

    /// The outcome of the mount procedure.
    public var result: NFS3Result<Okay, NFS3Nothing>
}

extension ByteBuffer {
    public mutating func readNFS3CallMount() throws -> MountCallMount {
        let dirPath = try self.readNFS3String()
        return MountCallMount(dirPath: dirPath)
    }

    @discardableResult public mutating func writeNFS3CallMount(_ call: MountCallMount) -> Int {
        self.writeNFS3String(call.dirPath)
    }

    @discardableResult public mutating func writeNFS3ReplyMount(_ reply: MountReplyMount) -> Int {
        var bytesWritten = self.writeNFS3ResultStatus(reply.result)

        switch reply.result {
        case .okay(let reply):
            bytesWritten += self.writeNFS3FileHandle(reply.fileHandle)
            precondition(
                reply.authFlavors == [.unix] || reply.authFlavors == [.noAuth],
                "Sorry, anything but [.unix] / [.system] / [.noAuth] unimplemented."
            )
            bytesWritten += self.writeInteger(UInt32(reply.authFlavors.count), as: UInt32.self)
            for flavor in reply.authFlavors {
                bytesWritten += self.writeInteger(flavor.rawValue, as: UInt32.self)
            }
        case .fail(_, _):
            ()
        }

        return bytesWritten
    }

    public mutating func readNFS3ReplyMount() throws -> MountReplyMount {
        let result = try self.readNFS3Result(
            readOkay: { buffer -> MountReplyMount.Okay in
                let fileHandle = try buffer.readNFS3FileHandle()
                let authFlavors = try buffer.readNFS3List(readEntry: { buffer in
                    try buffer.readRPCAuthFlavor()
                })
                return MountReplyMount.Okay(fileHandle: fileHandle, authFlavors: authFlavors)

            },
            readFail: { _ in NFS3Nothing() }
        )
        return MountReplyMount(result: result)
    }
}
