///|
fn decode_or_fail(text : String) -> Bytes {
  match @moon_webpush.base64url_decode(text) {
    Ok(bytes) => bytes
    Err(_) => abort("invalid base64url test fixture")
  }
}

///|
test "build and verify a VAPID authorization header" {
  let private_key = decode_or_fail("yfWPiYE-n46HLnH0KqZOF1fJJU3MYrct3AELtAQ-oRw")
  let config = @moon_webpush.VapidConfig::new(
    private_key,
    "mailto:test@example.com",
  )
  let now_ms = 1700000000000UL
  let authorization = match @moon_webpush.build_vapid_authorization_at(
    config,
    "https://push.example.net:443/push/abc",
    now_ms,
  ) {
    Ok(value) => value
    Err(_) => fail("VAPID generation failed")
  }
  assert_true(authorization.has_prefix("vapid t="))
  let separator = match authorization.find(", k=") {
    Some(index) => index
    None => fail("missing VAPID k parameter")
  }
  let token = authorization[8:separator].to_owned()
  let public_key_b64 = authorization[separator + 4:].to_owned()
  assert_eq(
    public_key_b64,
    "BP4z9KsN6nGRTbVYI_c7VJSPQTBtkgcy27mlmlMoZIIgDll6e3vCYLocInmYWAmS6TlzAC8wEqKK6PBru3jl7A8",
  )
  let last_dot = match token.rev_find(".") {
    Some(index) => index
    None => fail("JWT has no signature")
  }
  let signing_input = token[:last_dot].to_owned()
  let signature_b64 = token[last_dot + 1:].to_owned()
  let signature = decode_or_fail(signature_b64)
  let public_key = decode_or_fail(public_key_b64)
  let verifier = try @ecdsa.PublicKey::new(
    public_key[:],
    curve=@curve.Curve::P256,
  ) catch {
    _ => fail("invalid VAPID public key")
  }
  assert_true(
    verifier.verify(@moon_webpush.utf8_bytes(signing_input), signature[:]),
  )
  let first_dot = match token.find(".") {
    Some(index) => index
    None => fail("JWT has no payload separator")
  }
  let payload_b64 = token[first_dot + 1:last_dot].to_owned()
  let payload = decode_or_fail(payload_b64)
  let payload_text = @utf8.decode(payload)
  let claims = try @json.parse(payload_text) catch {
    _ => fail("invalid JWT payload JSON")
  }
  let object = match claims {
    @json.Json::Object(object) => object
    _ => fail("JWT payload must be an object")
  }
  match object.get("aud") {
    Some(@json.Json::String(aud)) => assert_eq(aud, "https://push.example.net")
    _ => fail("missing aud claim")
  }
  match object.get("exp") {
    Some(@json.Json::Number(exp, ..)) => {
      assert_eq(exp, 1700003600.0)
    }
    _ => fail("missing exp claim")
  }
  match object.get("sub") {
    Some(@json.Json::String(sub)) => assert_eq(sub, "mailto:test@example.com")
    _ => fail("missing sub claim")
  }
}

///|
test "reject invalid VAPID subjects and keys" {
  let config = @moon_webpush.VapidConfig::new(
    Bytes::make(32, b'\x01'),
    "http://example.com/contact",
  )
  assert_true(
    @moon_webpush.build_vapid_authorization_at(
      config,
      "https://push.example.net/push/abc",
      1700000000000UL,
    ) is Err(_),
  )
  let short_key = @moon_webpush.VapidConfig::new(
    Bytes::make(16, b'\x01'),
    "mailto:test@example.com",
  )
  assert_true(
    @moon_webpush.build_vapid_authorization_at(
      short_key,
      "https://push.example.net/push/abc",
      1700000000000UL,
    ) is Err(_),
  )
}
