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

// MARK: - PathConf

/// An NFSv3 path configuration call querying POSIX path properties for an object.
///
/// Corresponds to `NFSPROC3_PATHCONF` in [RFC 1813, Section 3.3.20](https://www.rfc-editor.org/rfc/rfc1813#section-3.3.20).
public struct NFS3CallPathConf: Hashable & Sendable {
    /// Creates a path configuration call for the given file handle.
    public init(object: NFS3FileHandle) {
        self.object = object
    }

    /// The file handle of the target object.
    public var object: NFS3FileHandle
}

/// An NFSv3 path configuration reply containing POSIX path properties or an error status.
///
/// Corresponds to the `NFSPROC3_PATHCONF` reply in [RFC 1813, Section 3.3.20](https://www.rfc-editor.org/rfc/rfc1813#section-3.3.20).
public struct NFS3ReplyPathConf: Hashable & Sendable {
    /// Creates a path configuration reply with the given result.
    public init(result: NFS3Result<NFS3ReplyPathConf.Okay, NFS3ReplyPathConf.Fail>) {
        self.result = result
    }

    /// The payload of a successful path configuration reply.
    public struct Okay: Hashable & Sendable {
        /// Creates a successful path configuration payload.
        public init(
            attributes: NFS3FileAttr?,
            linkMax: UInt32,
            nameMax: UInt32,
            noTrunc: NFS3Bool,
            chownRestricted: NFS3Bool,
            caseInsensitive: NFS3Bool,
            casePreserving: NFS3Bool
        ) {
            self.attributes = attributes
            self.linkMax = linkMax
            self.nameMax = nameMax
            self.noTrunc = noTrunc
            self.chownRestricted = chownRestricted
            self.caseInsensitive = caseInsensitive
            self.casePreserving = casePreserving
        }

        /// Optional post-operation attributes of the target object.
        public var attributes: NFS3FileAttr?
        /// Maximum number of hard links to an object.
        public var linkMax: UInt32
        /// Maximum length of a file name component in bytes.
        public var nameMax: UInt32
        /// A Boolean value that indicates whether the server rejects overly long file names instead of truncating them.
        ///
        /// When `true`, names longer than ``nameMax`` fail with an error rather than being truncated.
        public var noTrunc: NFS3Bool
        /// A Boolean value that indicates whether changing file ownership is restricted to privileged callers.
        public var chownRestricted: NFS3Bool
        /// A Boolean value that indicates whether file name comparisons are case-insensitive.
        public var caseInsensitive: NFS3Bool
        /// A Boolean value that indicates whether the server preserves file name casing.
        public var casePreserving: NFS3Bool
    }

    /// The payload of a failed path configuration reply.
    public struct Fail: Hashable & Sendable {
        /// Creates a failed path configuration payload.
        public init(attributes: NFS3FileAttr?) {
            self.attributes = attributes
        }

        /// Optional post-operation attributes of the target object.
        public var attributes: NFS3FileAttr?
    }

    /// The outcome of the path configuration procedure.
    public var result: NFS3Result<Okay, Fail>
}

extension ByteBuffer {
    public mutating func readNFS3CallPathConf() throws -> NFS3CallPathConf {
        let fileHandle = try self.readNFS3FileHandle()
        return NFS3CallPathConf(object: fileHandle)
    }

    @discardableResult public mutating func writeNFS3CallPathConf(_ call: NFS3CallPathConf) -> Int {
        self.writeNFS3FileHandle(call.object)
    }

    public mutating func readNFS3ReplyPathConf() throws -> NFS3ReplyPathConf {
        NFS3ReplyPathConf(
            result: try self.readNFS3Result(
                readOkay: { buffer in
                    let attrs = try buffer.readNFS3Optional { buffer in
                        try buffer.readNFS3FileAttr()
                    }
                    guard
                        let values = buffer.readMultipleIntegers(
                            as: (UInt32, UInt32, UInt32, UInt32, UInt32, UInt32).self
                        )
                    else {
                        throw NFS3Error.illegalRPCTooShort
                    }

                    return NFS3ReplyPathConf.Okay(
                        attributes: attrs,
                        linkMax: values.0,
                        nameMax: values.1,
                        noTrunc: values.2 == 0 ? false : true,
                        chownRestricted: values.3 == 0 ? false : true,
                        caseInsensitive: values.4 == 0 ? false : true,
                        casePreserving: values.5 == 0 ? false : true
                    )
                },
                readFail: { buffer in
                    let attrs = try buffer.readNFS3Optional { buffer in
                        try buffer.readNFS3FileAttr()
                    }
                    return NFS3ReplyPathConf.Fail(attributes: attrs)
                }
            )
        )
    }

    @discardableResult public mutating func writeNFS3ReplyPathConf(_ pathconf: NFS3ReplyPathConf) -> Int {
        var bytesWritten = self.writeNFS3ResultStatus(pathconf.result)

        switch pathconf.result {
        case .okay(let pathconf):
            bytesWritten +=
                self.writeNFS3Optional(pathconf.attributes, writer: { $0.writeNFS3FileAttr($1) })
                + self.writeMultipleIntegers(
                    pathconf.linkMax,
                    pathconf.nameMax,
                    pathconf.noTrunc ? UInt32(1) : 0,
                    pathconf.chownRestricted ? UInt32(1) : 0,
                    pathconf.caseInsensitive ? UInt32(1) : 0,
                    pathconf.casePreserving ? UInt32(1) : 0
                )
        case .fail(_, let fail):
            bytesWritten += self.writeNFS3Optional(fail.attributes, writer: { $0.writeNFS3FileAttr($1) })
        }
        return bytesWritten
    }
}
