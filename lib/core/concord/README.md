# Concord transport foundation

This directory contains an isolated Dart transport layer for the Concord migration.

- `errors.dart`: protocol error mapping.
- `frame_channel.dart`: generation-aware framed transport contract.
- `ffi_channel.dart`: Android/in-process FFI session channel for `libconcord.so`.
- `rpc_client.dart`: initial JSON-RPC handshake, request, timeout, cancellation, and event transport.

The client is not yet wired into the production Core provider. The current QNDXX Mihomo backend remains the active runtime until the typed CoreApi/provider migration, Android JNI/VPN lifecycle, desktop daemon/IPC, and compatibility tests are complete.

Upstream transport source: `concord-net/FlClash`, branch `main`, observed 2026-12-25.
