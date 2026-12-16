///|
test "generate a usable VAPID key pair" {
  let pair = match VapidKeyPair::generate() {
    Ok(pair) => pair
    Err(_) => fail("VAPID key generation failed")
  }
  assert_eq(pair.private_key.length(), 32)
  assert_eq(pair.public_key.length(), 65)
  assert_eq(pair.public_key[0], b'\x04')
  let config = pair.config("mailto:test@example.com")
  let authorization = match
    build_vapid_authorization_at(
      config, "https://push.example.net/push/abc", 1700000000000UL,
    ) {
    Ok(value) => value
    Err(_) => fail("generated VAPID key was unusable")
  }
  assert_true(authorization.has_prefix("vapid t="))
  assert_true(authorization.has_suffix(pair.public_key_b64url()))
}
