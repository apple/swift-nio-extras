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

// MARK: - Readlink

/// An NFSv3 read-link call reading the target path of a symbolic link.
///
/// Corresponds to `NFSPROC3_READLINK` in [RFC 1813, Section 3.3.5](https://www.rfc-editor.org/rfc/rfc1813#section-3.3.5).
public struct NFS3CallReadlink: Hashable & Sendable {
    /// Creates a read-link call for the given symbolic link handle.
    public init(symlink: NFS3FileHandle) {
        self.symlink = symlink
    }

    /// The file handle of the symbolic link to read.
    public var symlink: NFS3FileHandle
}

/// An NFSv3 read-link reply containing the symbolic link target path or an error status.
///
/// Corresponds to the `NFSPROC3_READLINK` reply in [RFC 1813, Section 3.3.5](https://www.rfc-editor.org/rfc/rfc1813#section-3.3.5).
public struct NFS3ReplyReadlink: Hashable & Sendable {
    /// Creates a read-link reply with the given result.
    public init(result: NFS3Result<NFS3ReplyReadlink.Okay, NFS3ReplyReadlink.Fail>) {
        self.result = result
    }

    /// The payload of a successful read-link reply.
    public struct Okay: Hashable & Sendable {
        /// Creates a successful read-link payload.
        public init(symlinkAttributes: NFS3FileAttr? = nil, target: String) {
            self.symlinkAttributes = symlinkAttributes
            self.target = target
        }

        /// Optional post-operation attributes of the symbolic link.
        public var symlinkAttributes: NFS3FileAttr?
        /// The target path stored in the symbolic link.
        public var target: String
    }

    /// The payload of a failed read-link reply.
    public struct Fail: Hashable & Sendable {
        /// Creates a failed read-link payload.
        public init(symlinkAttributes: NFS3FileAttr? = nil) {
            self.symlinkAttributes = symlinkAttributes
        }

        /// Optional post-operation attributes of the symbolic link.
        public var symlinkAttributes: NFS3FileAttr?
    }

    /// The outcome of the read-link procedure.
    public var result: NFS3Result<Okay, Fail>
}

extension ByteBuffer {
    public mutating func readNFS3CallReadlink() throws -> NFS3CallReadlink {
        let symlink = try self.readNFS3FileHandle()

        return .init(symlink: symlink)
    }

    @discardableResult public mutating func writeNFS3CallReadlink(_ call: NFS3CallReadlink) -> Int {
        self.writeNFS3FileHandle(call.symlink)
    }

    public mutating func readNFS3ReplyReadlink() throws -> NFS3ReplyReadlink {
        NFS3ReplyReadlink(
            result: try self.readNFS3Result(
                readOkay: { buffer in
                    let attrs = try buffer.readNFS3Optional { try $0.readNFS3FileAttr() }
                    let target = try buffer.readNFS3String()

                    return NFS3ReplyReadlink.Okay(symlinkAttributes: attrs, target: target)
                },
                readFail: { buffer in
                    let attrs = try buffer.readNFS3Optional { try $0.readNFS3FileAttr() }
                    return NFS3ReplyReadlink.Fail(symlinkAttributes: attrs)
                }
            )
        )
    }

    @discardableResult public mutating func writeNFS3ReplyReadlink(_ reply: NFS3ReplyReadlink) -> Int {
        var bytesWritten = self.writeNFS3ResultStatus(reply.result)

        switch reply.result {
        case .okay(let okay):
            bytesWritten +=
                self.writeNFS3Optional(okay.symlinkAttributes, writer: { $0.writeNFS3FileAttr($1) })
                + self.writeNFS3String(okay.target)
        case .fail(_, let fail):
            bytesWritten += self.writeNFS3Optional(fail.symlinkAttributes, writer: { $0.writeNFS3FileAttr($1) })
        }
        return bytesWritten
    }
}
