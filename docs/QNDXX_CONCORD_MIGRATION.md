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
- [ ] Native bridge integrated.
- [ ] Dart core adapter integrated.
- [ ] Android JNI/TUN integration complete.
- [ ] Desktop daemon and Helper integration complete.
- [ ] Compatibility and platform test matrix passed.
- [ ] Production rollout approved.

A successful CI build alone does not mark a migration stage complete. Each unchecked stage requires source review and relevant runtime tests.
