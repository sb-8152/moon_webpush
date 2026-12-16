# Changelog

## v1.0.0

- Add VAPID key-pair generation and configuration helper.
- Add optional `legacy_aesgcm` package for draft-ietf-webpush-encryption-04.
- Add benchmarks for request construction, encryption, and response classification.
- Freeze the public API and document the stable scope.

## v0.3.0

- Add server-side JS Fetch transport.
- Add host-provided callback transport for wasm-gc and embedded runtimes.
- Add timeout transport wrapper.
- Extend CI to check native, JS, and wasm-gc host targets.

## v0.2.0

- Add tenant-safe VAPID token cache keyed by origin, key fingerprint, and subject.
- Add optional retry policy with TTL and Retry-After bounds.
- Add endpoint host allowlist policy.
- Add VAPID cache, retry, and allowlist tests.

## v0.1.0

- Add subscription parsing and validation.
- Add VAPID ES256 JWT and Authorization header.
- Add RFC 8291 aes128gcm encryption and protocol test vector.
- Add request construction, response classification, and mock transport.
- Add native HTTP transport, CLI, runnable example, README, and CI.
