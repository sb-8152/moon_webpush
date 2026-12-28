# Changelog

> MoonBit 1.0 之前 mooncakes.io 仅接受 0.x 版本；仓库的 v1.1.0 功能里程碑首发为 mooncakes 版本 0.11.0，当前最新版本为 0.11.1。

## v0.11.1

- Add CLI dry-run mode that prints the generated request JSON without sending.
- Add a runnable batch send example.

## v1.1.0

- Add PushSubscription serialization and expiration checks.
- Add batch sending with per-item results, summary counts, tenant credentials, and bounded concurrency.
- Add cached retry helper combining VAPID token caching and retry.
- Parse HTTP-date Retry-After forms and add jitter to exponential backoff.
- Add VAPID cache size inspection, per-key invalidation, and expired-entry pruning.
- Return meaningful CLI exit codes for delivery outcomes.
- Add native HTTP transport integration test against a local server.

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
