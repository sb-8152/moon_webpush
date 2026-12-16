///|
fn request_test_decode(text : String) -> Bytes {
  match base64url_decode(text) {
    Ok(bytes) => bytes
    Err(_) => abort("invalid base64url fixture")
  }
}

///|
fn request_test_subscription() -> PushSubscription {
  let text = "{" +
    "\"endpoint\":\"https://push.example.net/push/abc\"," +
    "\"expirationTime\":null," +
    "\"keys\":{" +
    "\"p256dh\":\"BCVxsr7N_eNgVRqvHtD0zTZsEc6-VV-JvLexhqUzORcxaOzi6-AYWXvTBHm4bjyPjs7Vd8pZGH6SRpkNtoIAiw4\"," +
    "\"auth\":\"BTBZMqHH6r4Tts7J_aSIgg\"" +
    "}" +
    "}"
  match parse_subscription(text) {
    Ok(subscription) => subscription
    Err(_) => abort("invalid subscription fixture")
  }
}

///|
fn request_test_vapid() -> VapidConfig {
  VapidConfig::new(
    request_test_decode("yfWPiYE-n46HLnH0KqZOF1fJJU3MYrct3AELtAQ-oRw"),
    "mailto:test@example.com",
  )
}

///|
test "build a data-less Web Push request" {
  let request = match
    build_request(
      request_test_subscription(),
      None,
      request_test_vapid(),
      SendOptions::new(),
    ) {
    Ok(request) => request
    Err(_) => fail("request construction failed")
  }
  assert_eq(request.verb, "POST")
  assert_eq(request.url, "https://push.example.net/push/abc")
  assert_eq(request.headers.get("TTL"), Some("86400"))
  assert_eq(request.headers.get("Urgency"), Some("normal"))
  match request.headers.get("Authorization") {
    Some(value) => assert_true(value.has_prefix("vapid t="))
    None => fail("Authorization header is missing")
  }
  assert_true(request.body is None)
  assert_true(request.headers.get("Content-Encoding") is None)
  assert_true(request.headers.get("Content-Type") is None)
}

///|
test "build an encrypted Web Push request with topic" {
  let options = {
    ttl: 60,
    urgency: High,
    topic: Some("update-1"),
    allowed_hosts: None,
  }
  let request = match
    build_request(
      request_test_subscription(),
      Some(b"hello"),
      request_test_vapid(),
      options,
    ) {
    Ok(request) => request
    Err(_) => fail("request construction failed")
  }
  assert_eq(request.headers.get("TTL"), Some("60"))
  assert_eq(request.headers.get("Urgency"), Some("high"))
  assert_eq(request.headers.get("Topic"), Some("update-1"))
  assert_eq(request.headers.get("Content-Encoding"), Some("aes128gcm"))
  assert_eq(
    request.headers.get("Content-Type"),
    Some("application/octet-stream"),
  )
  assert_true(request.body is Some(_))
}

///|
test "allowed_hosts rejects a non-allowlisted endpoint" {
  assert_true(
    build_request(request_test_subscription(), None, request_test_vapid(), {
      ttl: 60,
      urgency: Normal,
      topic: None,
      allowed_hosts: Some(["other.example.net"]),
    })
    is Err(_),
  )
  assert_true(
    build_request(request_test_subscription(), None, request_test_vapid(), {
      ttl: 60,
      urgency: Normal,
      topic: None,
      allowed_hosts: Some(["push.example.net"]),
    })
    is Ok(_),
  )
}

///|
test "reject invalid delivery options" {
  assert_true(
    build_request(request_test_subscription(), None, request_test_vapid(), {
      ttl: -1,
      urgency: Normal,
      topic: None,
      allowed_hosts: None,
    })
    is Err(_),
  )
  assert_true(
    build_request(request_test_subscription(), None, request_test_vapid(), {
      ttl: 60,
      urgency: Normal,
      topic: Some("bad topic"),
      allowed_hosts: None,
    })
    is Err(_),
  )
  assert_true(
    build_request(request_test_subscription(), None, request_test_vapid(), {
      ttl: 60,
      urgency: Normal,
      topic: Some("123456789012345678901234567890123"),
      allowed_hosts: None,
    })
    is Err(_),
  )
}
