# QNDXX Concord Migration

## Scope and safety

- Work only on `qndxx/concord-migration`; keep `qndxx/qndxx` as the production baseline.
- Keep the Mihomo submodule and current runtime available as a rollback path until all platform gates pass.
- Do not publish Releases from this branch.
- Preserve QNDXX branding, Android application ID `qndxx.app`, XBoard authentication/subscription flows, Crisp integration, and existing service lifecycle behavior.

## Pinned engine source

The `concord` git submodule is pinned to upstream `concord-net/concord` commit
`7305c410cbba7d09e75aef7f9e74c8cf85f375c3` (the upstream `main` head observed when this migration began).

## Migration stages

1. **Foundation:** register the Concord submodule and document the pin. No runtime switch.
2. **Native bridge:** port the upstream `plugins/native` Flutter/Rust bridge and its build hooks without replacing QNDXX-specific Rust APIs blindly.
3. **Dart core adapter:** introduce a Concord-backed core adapter behind the existing provider boundary; preserve XBoard code and adapt config, proxy, traffic, connection, route, and service-state APIs.
4. **Android:** port Cargo/NDK/JNI packaging and adopt-fd TUN ownership while retaining QNDXX VPN permission, service recovery, tile, plugin, and Crisp behavior.
5. **Desktop:** port Concord daemon lifecycle, authenticated IPC, and Helper protocol together; preserve platform permissions and firewall behavior.
6. **Compatibility and release gates:** validate subscriptions, decryption, proxy groups/rules/DNS, VLESS XHTTP/ECH/encryption, and Android/Windows/macOS/Linux lifecycle before any runtime default switch or release.

## Current status

- [x] Concord submodule registered and pinned.
- [x] Isolated Dart FFI frame channel and JSON-RPC handshake/request client staged.
- [x] Dart FFI transport fake-library test added.
- [x] Desktop HMAC IPC handshake staged with protocol-vector and peer tests.
- [x] Android JNI crate, JNI callbacks, Kotlin native loader, and NativeCore facade staged.
- [x] Android Cargo/NDK build task added as an opt-in migration-branch build alongside the legacy Mihomo AAR.
- [x] Android service-side Concord JSON-RPC client and parallel ConcordCore TUN facade staged.
- [ ] Android Cargo/NDK CI build passed.
- [ ] QNDXX Android VPN service switched behind a tested runtime gate; adopt-fd ownership and rollback verified.
- [ ] Desktop authenticated transport, Concord daemon lifecycle, and Helper protocol integrated.
- [ ] Typed Dart Core API/provider and QNDXX state/config mapping integrated.
- [ ] XBoard, subscription, node/protocol, config, and platform compatibility matrix passed.
- [ ] Production rollout approved.

**Important:** the existing Mihomo backend and QNDXX VpnService remain the active runtime. The new JNI/Concord code is parallel and not yet called by production service paths. The current Actions run is queued; no build or runtime test is being reported as passed.

A successful CI build alone does not mark a migration stage complete. Each unchecked stage requires source review and relevant runtime tests.