# Concord Android JNI bridge (staged)

Rust JNI source ported from upstream Concord FlClash. It exposes Concord's C ABI to the Android :core module and provides the in-process Dart session transport plus TUN file-descriptor adoption.

This is staged source only. The existing QNDXX gomobile/Mihomo build remains active. Do not load `core_jni` until the Gradle Cargo/NDK build produces both `libcore_jni.so` and its linked `libconcord.so`, and the QNDXX VPN service has been adapted to the adopt-fd ownership contract.

Upstream source: `concord-net/FlClash`, branch `main`.
