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

/// A Mount version 3 null call used to verify server reachability.
///
/// Corresponds to the `MOUNTPROC3_NULL` procedure in [RFC 1813, Appendix I](https://www.rfc-editor.org/rfc/rfc1813#appendix-I).
public struct MountCallNull: Hashable & Sendable {
    /// Creates a Mount null call.
    public init() {}
}

extension ByteBuffer {
    public mutating func readMountCallNull() throws -> MountCallNull {
        MountCallNull()
    }

    @discardableResult public mutating func writeMountCallNull(_ call: MountCallNull) -> Int {
        0
    }
}
