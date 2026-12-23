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

// MARK: - Null

/// An NFSv3 null call used to verify server reachability.
///
/// Corresponds to `NFSPROC3_NULL` in [RFC 1813, Section 3.3.0](https://www.rfc-editor.org/rfc/rfc1813#section-3.3.0).
public struct NFS3CallNull: Hashable & Sendable {
    /// Creates an NFSv3 null call.
    public init() {}
}

extension ByteBuffer {
    public mutating func readNFS3CallNull() throws -> NFS3CallNull {
        NFS3CallNull()
    }

    @discardableResult public mutating func writeNFS3CallNull(_ call: NFS3CallNull) -> Int {
        0
    }
}
