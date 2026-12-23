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

// MARK: - Lookup

/// An NFSv3 lookup call resolving a file name within a directory.
///
/// Corresponds to `NFSPROC3_LOOKUP` in [RFC 1813, Section 3.3.3](https://www.rfc-editor.org/rfc/rfc1813#section-3.3.3).
public struct NFS3CallLookup: Hashable & Sendable {
    /// Creates a lookup call for an entry name in the given directory.
    public init(dir: NFS3FileHandle, name: String) {
        self.dir = dir
        self.name = name
    }

    /// The file handle of the directory to search.
    public var dir: NFS3FileHandle
    /// The file name to look up within the directory.
    public var name: String
}

/// An NFSv3 lookup reply containing the resolved file handle or an error status.
///
/// Corresponds to the `NFSPROC3_LOOKUP` reply in [RFC 1813, Section 3.3.3](https://www.rfc-editor.org/rfc/rfc1813#section-3.3.3).
public struct NFS3ReplyLookup: Hashable & Sendable {
    /// Creates a lookup reply with the given result.
    public init(result: NFS3Result<NFS3ReplyLookup.Okay, NFS3ReplyLookup.Fail>) {
        self.result = result
    }

    /// The payload of a successful lookup reply.
    public struct Okay: Hashable & Sendable {
        /// Creates a successful lookup payload.
        public init(fileHandle: NFS3FileHandle, attributes: NFS3FileAttr?, dirAttributes: NFS3FileAttr?) {
            self.fileHandle = fileHandle
            self.attributes = attributes
            self.dirAttributes = dirAttributes
        }

        /// The file handle of the looked-up entry.
        public var fileHandle: NFS3FileHandle
        /// Optional post-operation attributes of the looked-up entry.
        public var attributes: NFS3FileAttr?
        /// Optional post-operation attributes of the parent directory.
        public var dirAttributes: NFS3FileAttr?
    }

    /// The payload of a failed lookup reply.
    public struct Fail: Hashable & Sendable {
        /// Creates a failed lookup payload.
        public init(dirAttributes: NFS3FileAttr? = nil) {
            self.dirAttributes = dirAttributes
        }

        /// Optional post-operation attributes of the parent directory.
        public var dirAttributes: NFS3FileAttr?
    }

    /// The outcome of the lookup procedure.
    public var result: NFS3Result<Okay, Fail>
}

extension ByteBuffer {
    public mutating func readNFS3CallLookup() throws -> NFS3CallLookup {
        let dir = try self.readNFS3FileHandle()
        let name = try self.readNFS3String()
        return NFS3CallLookup(dir: dir, name: name)
    }

    @discardableResult public mutating func writeNFS3CallLookup(_ call: NFS3CallLookup) -> Int {
        self.writeNFS3FileHandle(call.dir)
            + self.writeNFS3String(call.name)
    }

    public mutating func readNFS3ReplyLookup() throws -> NFS3ReplyLookup {
        NFS3ReplyLookup(
            result: try self.readNFS3Result(
                readOkay: { buffer in
                    let fileHandle = try buffer.readNFS3FileHandle()
                    let attrs = try buffer.readNFS3Optional { buffer in
                        try buffer.readNFS3FileAttr()
                    }
                    let dirAttrs = try buffer.readNFS3Optional { buffer in
                        try buffer.readNFS3FileAttr()
                    }

                    return NFS3ReplyLookup.Okay(fileHandle: fileHandle, attributes: attrs, dirAttributes: dirAttrs)
                },
                readFail: { buffer in
                    let attrs = try buffer.readNFS3Optional { buffer in
                        try buffer.readNFS3FileAttr()
                    }
                    return NFS3ReplyLookup.Fail(dirAttributes: attrs)
                }
            )
        )
    }

    @discardableResult public mutating func writeNFS3ReplyLookup(_ lookupResult: NFS3ReplyLookup) -> Int {
        var bytesWritten = 0

        switch lookupResult.result {
        case .okay(let result):
            bytesWritten +=
                self.writeInteger(NFS3Status.ok.rawValue)
                + self.writeNFS3FileHandle(result.fileHandle)
            if let attrs = result.attributes {
                bytesWritten +=
                    self.writeInteger(1, as: UInt32.self)
                    + self.writeNFS3FileAttr(attrs)
            } else {
                bytesWritten += self.writeInteger(0, as: UInt32.self)
            }
            if let attrs = result.dirAttributes {
                bytesWritten +=
                    self.writeInteger(1, as: UInt32.self)
                    + self.writeNFS3FileAttr(attrs)
            } else {
                bytesWritten += self.writeInteger(0, as: UInt32.self)
            }
        case .fail(let status, let fail):
            precondition(status != .ok)
            bytesWritten += self.writeInteger(status.rawValue)
            if let attrs = fail.dirAttributes {
                bytesWritten +=
                    self.writeInteger(1, as: UInt32.self)
                    + self.writeNFS3FileAttr(attrs)
            } else {
                bytesWritten += self.writeInteger(0, as: UInt32.self)
            }
        }
        return bytesWritten
    }
}
