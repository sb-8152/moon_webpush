///|
fn cache_test_decode(text : String) -> Bytes {
  match base64url_decode(text) {
    Ok(bytes) => bytes
    Err(_) => abort("invalid base64url fixture")
  }
}

///|
fn cache_test_config_a() -> VapidConfig {
  VapidConfig::new(
    cache_test_decode("yfWPiYE-n46HLnH0KqZOF1fJJU3MYrct3AELtAQ-oRw"),
    "mailto:test@example.com",
  )
}

///|
fn cache_test_config_b() -> VapidConfig {
  let key = @ecdsa.PrivateKey::generate(@rng.source, curve=@curve.Curve::P256) catch {
    _ => abort("failed to generate a test VAPID key")
  }
  VapidConfig::new(key.bytes(), "mailto:test@example.com")
}

///|
test "cache key includes origin, key, and subject" {
  let cache = VapidTokenCache::new()
  let t0 = 1700000000000UL
  let a1 = match
    cache.authorization(
      cache_test_config_a(),
      "https://push.example.net/push/a",
      t0,
    ) {
    Ok(value) => value
    Err(_) => fail("cache miss failed")
  }
  let a2 = match
    cache.authorization(
      cache_test_config_a(),
      "https://push.example.net/push/b",
      t0 + 1000UL,
    ) {
    Ok(value) => value
    Err(_) => fail("cache hit failed")
  }
  assert_eq(a1, a2)
  let b = match
    cache.authorization(
      cache_test_config_b(),
      "https://push.example.net/push/a",
      t0 + 2000UL,
    ) {
    Ok(value) => value
    Err(_) => fail("second tenant failed")
  }
  assert_true(a1 != b)
  let other_subject = VapidConfig::new(
    cache_test_decode("yfWPiYE-n46HLnH0KqZOF1fJJU3MYrct3AELtAQ-oRw"),
    "mailto:other@example.com",
  )
  let c = match
    cache.authorization(
      other_subject,
      "https://push.example.net/push/a",
      t0 + 3000UL,
    ) {
    Ok(value) => value
    Err(_) => fail("second subject failed")
  }
  assert_true(a1 != c)
}

///|
test "cache refreshes before expiration" {
  let cache = VapidTokenCache::new()
  let t0 = 1700000000000UL
  let first = match
    cache.authorization(
      cache_test_config_a(),
      "https://push.example.net/push/a",
      t0,
    ) {
    Ok(value) => value
    Err(_) => fail("initial authorization failed")
  }
  let second = match
    cache.authorization(
      cache_test_config_a(),
      "https://push.example.net/push/a",
      t0 + 7200000UL,
    ) {
    Ok(value) => value
    Err(_) => fail("refresh failed")
  }
  assert_true(first != second)
}

///|
test "clear removes cached authorizations" {
  let cache = VapidTokenCache::new()
  let t0 = 1700000000000UL
  let first = match
    cache.authorization(
      cache_test_config_a(),
      "https://push.example.net/push/a",
      t0,
    ) {
    Ok(value) => value
    Err(_) => fail("initial authorization failed")
  }
  cache.clear()
  let second = match
    cache.authorization(
      cache_test_config_a(),
      "https://push.example.net/push/a",
      t0 + 1000UL,
    ) {
    Ok(value) => value
    Err(_) => fail("authorization after clear failed")
  }
  assert_true(first != second)
}

///|
test "cache supports invalidation, size inspection, and expiry pruning" {
  let cache = VapidTokenCache::new()
  let t0 = 1700000000000UL
  let endpoint = "https://push.example.net/push/a"
  let first = match cache.authorization(cache_test_config_a(), endpoint, t0) {
    Ok(value) => value
    Err(_) => fail("initial authorization failed")
  }
  assert_eq(cache.len(), 1)
  let _ = match
    cache.authorization(cache_test_config_b(), endpoint, t0 + 1000UL) {
    Ok(value) => value
    Err(_) => fail("second tenant failed")
  }
  assert_eq(cache.len(), 2)
  assert_eq(cache.prune_expired(t0 + 1UL), 0)
  match cache.invalidate(cache_test_config_a(), endpoint) {
    Ok(_) => ()
    Err(_) => fail("cache invalidation failed")
  }
  assert_eq(cache.len(), 1)
  let after_invalidation = match
    cache.authorization(cache_test_config_a(), endpoint, t0 + 2000UL) {
    Ok(value) => value
    Err(_) => fail("authorization after invalidation failed")
  }
  assert_true(first != after_invalidation)
  assert_eq(cache.prune_expired(t0 + 7200000UL), 2)
  assert_eq(cache.len(), 0)
}
