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

/// A file system backend that handles NFSv3 and Mount protocol procedures without authentication.
///
/// Implement this protocol to serve a file system over NFSv3 using ``NFS3FileSystemServerHandler``
/// or ``NFS3FileSystemNoAuthHandler``. Each method receives a decoded procedure call and fulfills
/// the supplied promise with the corresponding reply.
///
/// Conforming types must be `Sendable`, because handlers may invoke these methods on an event loop.
@preconcurrency
public protocol NFS3FileSystemNoAuth: Sendable {
    // Must be Sendable; there are extensions which take an event loop and call these functions
    // on that event loop.

    /// Handles a Mount procedure call to export a file system path.
    ///
    /// - Parameters:
    ///   - call: The mount request specifying the directory path to mount.
    ///   - promise: The promise to fulfill with the mount reply.
    func mount(_ call: MountCallMount, promise: EventLoopPromise<MountReplyMount>)

    /// Handles an Unmount procedure call to release a mounted path.
    ///
    /// - Parameters:
    ///   - call: The unmount request specifying the directory path to unmount.
    ///   - promise: The promise to fulfill with the unmount reply.
    func unmount(_ call: MountCallUnmount, promise: EventLoopPromise<MountReplyUnmount>)

    /// Retrieves attributes for a file system object.
    ///
    /// - Parameters:
    ///   - call: The `GETATTR` request identifying the target file handle.
    ///   - promise: The promise to fulfill with the object’s attributes.
    func getattr(_ call: NFS3CallGetAttr, promise: EventLoopPromise<NFS3ReplyGetAttr>)

    /// Retrieves static information about the file system.
    ///
    /// - Parameters:
    ///   - call: The `FSINFO` request identifying the target file handle.
    ///   - promise: The promise to fulfill with the file system information reply.
    func fsinfo(_ call: NFS3CallFSInfo, promise: EventLoopPromise<NFS3ReplyFSInfo>)

    /// Retrieves POSIX path configuration information for a file system object.
    ///
    /// - Parameters:
    ///   - call: The `PATHCONF` request identifying the target file handle.
    ///   - promise: The promise to fulfill with the path configuration reply.
    func pathconf(_ call: NFS3CallPathConf, promise: EventLoopPromise<NFS3ReplyPathConf>)

    /// Retrieves dynamic statistics for the file system, such as free space and file counts.
    ///
    /// - Parameters:
    ///   - call: The `FSSTAT` request identifying the target file handle.
    ///   - promise: The promise to fulfill with the file system statistics reply.
    func fsstat(_ call: NFS3CallFSStat, promise: EventLoopPromise<NFS3ReplyFSStat>)

    /// Checks access permissions for a file system object.
    ///
    /// - Parameters:
    ///   - call: The `ACCESS` request specifying the target handle and requested permissions.
    ///   - promise: The promise to fulfill with the granted access permissions.
    func access(_ call: NFS3CallAccess, promise: EventLoopPromise<NFS3ReplyAccess>)

    /// Looks up a file name within a directory.
    ///
    /// - Parameters:
    ///   - call: The `LOOKUP` request specifying the directory handle and entry name.
    ///   - promise: The promise to fulfill with the resolved file handle and attributes.
    func lookup(_ call: NFS3CallLookup, promise: EventLoopPromise<NFS3ReplyLookup>)

    /// Reads directory entries along with their file handles and attributes.
    ///
    /// - Parameters:
    ///   - call: The `READDIRPLUS` request specifying the directory handle, cookie, and byte limits.
    ///   - promise: The promise to fulfill with the extended directory entries.
    func readdirplus(_ call: NFS3CallReadDirPlus, promise: EventLoopPromise<NFS3ReplyReadDirPlus>)

    /// Reads bytes from a regular file.
    ///
    /// - Parameters:
    ///   - call: The `READ` request specifying the file handle, byte offset, and byte count.
    ///   - promise: The promise to fulfill with the read data and end-of-file status.
    func read(_ call: NFS3CallRead, promise: EventLoopPromise<NFS3ReplyRead>)

    /// Reads the target path of a symbolic link.
    ///
    /// - Parameters:
    ///   - call: The `READLINK` request identifying the symbolic link handle.
    ///   - promise: The promise to fulfill with the link’s target path.
    func readlink(_ call: NFS3CallReadlink, promise: EventLoopPromise<NFS3ReplyReadlink>)

    /// Updates attributes of a file system object.
    ///
    /// - Parameters:
    ///   - call: The `SETATTR` request specifying the target handle and new attribute values.
    ///   - promise: The promise to fulfill with the weak cache consistency reply.
    func setattr(_ call: NFS3CallSetattr, promise: EventLoopPromise<NFS3ReplySetattr>)

    /// Reads directory entries from a directory.
    ///
    /// A default implementation delegates to ``readdirplus(_:promise:)`` and strips the extra
    /// handles and attributes from the result.
    ///
    /// - Parameters:
    ///   - call: The `READDIR` request specifying the directory handle, cookie, and byte limit.
    ///   - promise: The promise to fulfill with the directory entries.
    func readdir(_ call: NFS3CallReadDir, promise: EventLoopPromise<NFS3ReplyReadDir>)

    /// Shuts down the file system backend and releases any held resources.
    ///
    /// - Parameter promise: The promise to fulfill when shutdown finishes.
    func shutdown(promise: EventLoopPromise<Void>)
}

extension NFS3FileSystemNoAuth {
    /// Reads directory entries by delegating to the extended directory-read method.
    ///
    /// This default implementation calls ``readdirplus(_:promise:)`` and strips the extra handles
    /// and attributes from the reply.
    ///
    /// - Parameters:
    ///   - call: The `READDIR` request specifying the directory handle, cookie, and byte limit.
    ///   - originalPromise: The promise to fulfill with the directory entries.
    public func readdir(_ call: NFS3CallReadDir, promise originalPromise: EventLoopPromise<NFS3ReplyReadDir>) {
        let promise = originalPromise.futureResult.eventLoop.makePromise(of: NFS3ReplyReadDirPlus.self)
        self.readdirplus(
            NFS3CallReadDirPlus(
                fileHandle: call.fileHandle,
                cookie: call.cookie,
                cookieVerifier: call.cookieVerifier,
                dirCount: NFS3Count(rawValue: .max),
                maxCount: call.maxResultByteCount
            ),

            promise: promise
        )

        promise.futureResult.whenComplete { readDirPlusResult in
            switch readDirPlusResult {
            case .success(let readDirPlusSuccessResult):
                switch readDirPlusSuccessResult.result {
                case .okay(let readDirPlusOkay):
                    originalPromise.succeed(
                        NFS3ReplyReadDir(
                            result: .okay(
                                .init(
                                    cookieVerifier: readDirPlusOkay.cookieVerifier,
                                    entries: readDirPlusOkay.entries.map { readDirPlusEntry in
                                        NFS3ReplyReadDir.Entry(
                                            fileID: readDirPlusEntry.fileID,
                                            fileName: readDirPlusEntry.fileName,
                                            cookie: readDirPlusEntry.cookie
                                        )
                                    },
                                    eof: readDirPlusOkay.eof
                                )
                            )
                        )
                    )
                case .fail(let nfsStatus, let readDirPlusFailure):
                    originalPromise.succeed(
                        NFS3ReplyReadDir(
                            result: .fail(
                                nfsStatus,
                                .init(dirAttributes: readDirPlusFailure.dirAttributes)
                            )
                        )
                    )

                }
            case .failure(let error):
                originalPromise.fail(error)
            }
        }
    }
}
