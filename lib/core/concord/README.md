# Concord transport foundation

This directory contains the first isolated Dart transport layer ported from upstream Concord FlClash.

- `errors.dart`: protocol error mapping.
- `frame_channel.dart`: generation-aware framed transport contract.
- `ffi_channel.dart`: Android/in-process FFI session channel for `libconcord.so`.

This code is intentionally not wired into the production Core provider yet. The current QNDXX Mihomo backend remains the active runtime until the Concord RPC client, backend lifecycle, Android JNI library, desktop daemon/IPC, and compatibility tests are migrated.

Upstream source: `concord-net/FlClash`, branch `main`, observed 2026-12-25.
