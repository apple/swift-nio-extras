# ``NIOSOCKS``

Add SOCKS v5 proxy support to SwiftNIO pipelines.

## Overview

`NIOSOCKS` implements the SOCKS v5 protocol defined in [RFC 1928](https://www.rfc-editor.org/rfc/rfc1928).

Add ``SOCKSClientHandler`` or ``SOCKSServerHandshakeHandler`` to the start of your channel pipeline to use this protocol. For a complete example, see the `NIOSOCKSClient` target.

## Topics

### Channel handlers
- ``SOCKSClientHandler``
- ``SOCKSServerHandshakeHandler``

### Client messages
- ``ClientMessage``
- ``ClientGreeting``
- ``SOCKSRequest``

### Server messages
- ``ServerMessage``
- ``SelectedAuthenticationMethod``
- ``SOCKSResponse``

### Supporting types
- ``AuthenticationMethod``
- ``SOCKSServerReply``
- ``SOCKSCommand``
- ``SOCKSAddress``
- ``SOCKSProxyEstablishedEvent``
- ``SOCKSError``
