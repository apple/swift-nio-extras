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

// MARK: - Setattr

/// An NFSv3 set-attributes call updating attributes of a file system object.
///
/// Corresponds to `NFSPROC3_SETATTR` in [RFC 1813, Section 3.3.2](https://www.rfc-editor.org/rfc/rfc1813#section-3.3.2).
public struct NFS3CallSetattr: Hashable & Sendable {
    /// Creates a set-attributes call for the given object and new attributes.
    public init(object: NFS3FileHandle, newAttributes: NFS3CallSetattr.Attributes, guard: NFS3Time? = nil) {
        self.object = object
        self.newAttributes = newAttributes
        self.guard = `guard`
    }

    /// The optional set of attributes to modify.
    public struct Attributes: Hashable & Sendable {
        /// Creates a set of attribute updates.
        public init(
            mode: NFS3FileMode? = nil,
            uid: NFS3UID? = nil,
            gid: NFS3GID? = nil,
            size: NFS3Size? = nil,
            atime: NFS3Time? = nil,
            mtime: NFS3Time? = nil
        ) {
            self.mode = mode
            self.uid = uid
            self.gid = gid
            self.size = size
            self.atime = atime
            self.mtime = mtime
        }

        /// The new file permission mode, if changing.
        public var mode: NFS3FileMode?
        /// The new owner user ID, if changing.
        public var uid: NFS3UID?
        /// The new owner group ID, if changing.
        public var gid: NFS3GID?
        /// The new file size in bytes, if changing.
        public var size: NFS3Size?
        /// The new last-access timestamp, if changing.
        public var atime: NFS3Time?
        /// The new last-modification timestamp, if changing.
        public var mtime: NFS3Time?

    }
    /// The file handle of the object to update.
    public var object: NFS3FileHandle
    /// The attributes to apply to the object.
    public var newAttributes: Attributes
    /// An optional change-time guard that prevents conflicting attribute updates.
    ///
    /// When provided, the server applies the update only if the object’s current `ctime` matches.
    public var `guard`: NFS3Time?
}

/// An NFSv3 set-attributes reply containing weak cache consistency data or an error status.
///
/// Corresponds to the `NFSPROC3_SETATTR` reply in [RFC 1813, Section 3.3.2](https://www.rfc-editor.org/rfc/rfc1813#section-3.3.2).
public struct NFS3ReplySetattr: Hashable & Sendable {
    /// Creates a set-attributes reply with the given result.
    public init(result: NFS3Result<NFS3ReplySetattr.Okay, NFS3ReplySetattr.Fail>) {
        self.result = result
    }

    /// The payload of a successful set-attributes reply.
    public struct Okay: Hashable & Sendable {
        /// Creates a successful set-attributes payload.
        public init(wcc: NFS3WeakCacheConsistencyData) {
            self.wcc = wcc
        }

        /// Weak cache consistency data for the updated object.
        public var wcc: NFS3WeakCacheConsistencyData
    }

    /// The payload of a failed set-attributes reply.
    public struct Fail: Hashable & Sendable {
        /// Creates a failed set-attributes payload.
        public init(wcc: NFS3WeakCacheConsistencyData) {
            self.wcc = wcc
        }

        /// Weak cache consistency data for the target object.
        public var wcc: NFS3WeakCacheConsistencyData
    }

    /// The outcome of the set-attributes procedure.
    public var result: NFS3Result<Okay, Fail>
}

extension ByteBuffer {
    private mutating func readNFS3CallSetattrAttributes() throws -> NFS3CallSetattr.Attributes {
        let mode = try self.readNFS3Optional { try $0.readNFS3FileMode() }
        let uid = try self.readNFS3Optional { try $0.readNFS3UID() }
        let gid = try self.readNFS3Optional { try $0.readNFS3GID() }
        let size = try self.readNFS3Optional { try $0.readNFS3Size() }
        let atime = try self.readNFS3Optional { try $0.readNFS3Time() }
        let mtime = try self.readNFS3Optional { try $0.readNFS3Time() }

        return .init(mode: mode, uid: uid, gid: gid, size: size, atime: atime, mtime: mtime)
    }

    private mutating func writeNFS3CallSetattrAttributes(_ attrs: NFS3CallSetattr.Attributes) -> Int {
        self.writeNFS3Optional(attrs.mode, writer: { $0.writeNFS3FileMode($1) })
            + self.writeNFS3Optional(attrs.uid, writer: { $0.writeNFS3UID($1) })
            + self.writeNFS3Optional(attrs.gid, writer: { $0.writeNFS3GID($1) })
            + self.writeNFS3Optional(attrs.size, writer: { $0.writeNFS3Size($1) })
            + self.writeNFS3Optional(attrs.atime, writer: { $0.writeNFS3Time($1) })
            + self.writeNFS3Optional(attrs.mtime, writer: { $0.writeNFS3Time($1) })
    }

    public mutating func readNFS3CallSetattr() throws -> NFS3CallSetattr {
        let object = try self.readNFS3FileHandle()
        let attributes = try self.readNFS3CallSetattrAttributes()
        let `guard` = try self.readNFS3Optional { try $0.readNFS3Time() }

        return .init(object: object, newAttributes: attributes, guard: `guard`)
    }

    @discardableResult public mutating func writeNFS3CallSetattr(_ call: NFS3CallSetattr) -> Int {
        self.writeNFS3FileHandle(call.object)
            + self.writeNFS3CallSetattrAttributes(call.newAttributes)
            + self.writeNFS3Optional(call.guard, writer: { $0.writeNFS3Time($1) })
    }

    public mutating func readNFS3ReplySetattr() throws -> NFS3ReplySetattr {
        NFS3ReplySetattr(
            result: try self.readNFS3Result(
                readOkay: { buffer in
                    NFS3ReplySetattr.Okay(wcc: try buffer.readNFS3WeakCacheConsistencyData())
                },
                readFail: { buffer in
                    NFS3ReplySetattr.Fail(wcc: try buffer.readNFS3WeakCacheConsistencyData())
                }
            )
        )
    }

    @discardableResult public mutating func writeNFS3ReplySetattr(_ reply: NFS3ReplySetattr) -> Int {
        var bytesWritten = self.writeNFS3ResultStatus(reply.result)

        switch reply.result {
        case .okay(let okay):
            bytesWritten += self.writeNFS3WeakCacheConsistencyData(okay.wcc)
        case .fail(_, let fail):
            bytesWritten += self.writeNFS3WeakCacheConsistencyData(fail.wcc)
        }
        return bytesWritten
    }
}
