# ``NIONFS3``

Implement NFSv3 and Mount protocol servers and wire codecs in SwiftNIO.

## Overview

``NIONFS3`` provides an NFS version 3 (RFC 1813), Mount version 3, and ONC RPC (RFC 5531) wire protocol implementation on top of SwiftNIO channels.

To serve a read-only or custom file system over NFSv3, conform to ``NFS3FileSystemNoAuth`` and add ``NFS3FileSystemServerHandler`` to your server channel pipeline. For lower-level control over RPC framing and message handling, compose ``NFS3CallDecoder``, ``NFS3ReplyEncoder``, ``NFS3CallEncoder``, ``NFS3ReplyDecoder``, and ``NFS3FileSystemNoAuthHandler`` directly.

## Topics

### File system servers

Implement a file system backend and attach it to a SwiftNIO server channel.

- ``NFS3FileSystemNoAuth``
- ``NFS3FileSystemServerHandler``
- ``NFS3FileSystemNoAuthHandler``

### Call and reply codecs

Encode and decode RPC-framed NFSv3 calls and replies.

- ``NFS3CallDecoder``
- ``NFS3CallEncoder``
- ``NFS3ReplyDecoder``
- ``NFS3ReplyEncoder``
- ``RPCNFS3Call``
- ``RPCNFS3Reply``
- ``NFS3Call``
- ``NFS3Reply``

### Mount procedures

Handle Mount version 3 requests for exporting and unmounting file systems.

- ``MountCallNull``
- ``MountCallMount``
- ``MountReplyMount``
- ``MountCallUnmount``
- ``MountReplyUnmount``

### Reading and directory procedures

Look up entries, read file data, traverse directories, and resolve symbolic links.

- ``NFS3CallLookup``
- ``NFS3ReplyLookup``
- ``NFS3CallRead``
- ``NFS3ReplyRead``
- ``NFS3CallReadDir``
- ``NFS3ReplyReadDir``
- ``NFS3CallReadDirPlus``
- ``NFS3ReplyReadDirPlus``
- ``NFS3CallReadlink``
- ``NFS3ReplyReadlink``

### Attributes and file system procedures

Inspect or update file metadata, check permissions, and query file system capabilities.

- ``NFS3CallNull``
- ``NFS3CallGetAttr``
- ``NFS3ReplyGetAttr``
- ``NFS3CallSetattr``
- ``NFS3ReplySetattr``
- ``NFS3CallAccess``
- ``NFS3ReplyAccess``
- ``NFS3CallFSInfo``
- ``NFS3ReplyFSInfo``
- ``NFS3CallFSStat``
- ``NFS3ReplyFSStat``
- ``NFS3CallPathConf``
- ``NFS3ReplyPathConf``

### File attributes and handles

- ``NFS3FileHandle``
- ``NFS3FileAttr``
- ``NFS3FileType``
- ``NFS3FileMode``
- ``NFS3Access``
- ``NFS3Time``
- ``NFS3WeakCacheConsistencyAttr``
- ``NFS3WeakCacheConsistencyData``

### NFSv3 values and results

- ``NFS3Result``
- ``NFS3Status``
- ``NFS3Nothing``
- ``NFS3Bool``
- ``NFS3UID``
- ``NFS3GID``
- ``NFS3Size``
- ``NFS3Offset``
- ``NFS3Count``
- ``NFS3FileID``
- ``NFS3SpecData``
- ``NFS3Cookie``
- ``NFS3CookieVerifier``
- ``NFS3PartialWriteNextStep``

### ONC RPC transport types

- ``RPCNFS3ProcedureID``
- ``RPCFragmentHeader``
- ``RPCMessage``
- ``RPCMessageType``
- ``RPCCall``
- ``RPCReply``
- ``RPCReplyStatus``
- ``RPCAcceptedReply``
- ``RPCAcceptedReplyStatus``
- ``RPCRejectedReply``
- ``RPCOpaqueAuth``
- ``RPCCredentials``
- ``RPCAuthFlavor``
- ``RPCAuthStatus``

### Errors

- ``NFS3Error``
- ``RPCErrors``
