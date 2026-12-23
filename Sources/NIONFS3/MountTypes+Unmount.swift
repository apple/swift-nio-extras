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

// MARK: - Unmount

/// A Mount version 3 unmount call notifying the server that a client has unmounted a path.
///
/// Corresponds to the `MOUNTPROC3_UMNT` procedure in [RFC 1813, Appendix I](https://www.rfc-editor.org/rfc/rfc1813#appendix-I).
public struct MountCallUnmount: Hashable & Sendable {
    /// Creates an unmount call for the given directory path.
    public init(dirPath: String) {
        self.dirPath = dirPath
    }

    /// The directory path being unmounted.
    public var dirPath: String
}

/// A Mount version 3 unmount reply acknowledging an unmount call.
public struct MountReplyUnmount: Hashable & Sendable {
    /// Creates an unmount reply.
    public init() {}
}

extension ByteBuffer {
    public mutating func readNFS3CallUnmount() throws -> MountCallUnmount {
        let dirPath = try self.readNFS3String()
        return MountCallUnmount(dirPath: dirPath)
    }

    @discardableResult public mutating func writeNFS3CallUnmount(_ call: MountCallUnmount) -> Int {
        self.writeNFS3String(call.dirPath)
    }

    @discardableResult public mutating func writeNFS3ReplyUnmount(_ reply: MountReplyUnmount) -> Int {
        0
    }

    public mutating func readNFS3ReplyUnmount() throws -> MountReplyUnmount {
        MountReplyUnmount()
    }
}
