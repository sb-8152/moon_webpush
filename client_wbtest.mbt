///|
fn client_test_decode(text : String) -> Bytes {
  match base64url_decode(text) {
    Ok(bytes) => bytes
    Err(_) => abort("invalid base64url fixture")
  }
}

///|
fn client_test_subscription() -> PushSubscription {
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
fn client_test_vapid() -> VapidConfig {
  VapidConfig::new(
    client_test_decode("yfWPiYE-n46HLnH0KqZOF1fJJU3MYrct3AELtAQ-oRw"),
    "mailto:test@example.com",
  )
}

///|
async test "send through a mock transport and classify success" {
  let mock = MockTransport::new([
    Ok({ status: 201, headers: Map([]), body: b"created", }),
  ])
  let transport : &Transport = mock
  let result = send(
    transport,
    client_test_subscription(),
    None,
    client_test_vapid(),
    SendOptions::new(),
  )
  match result {
    Ok(delivery) => {
      assert_eq(delivery.status, 201)
      assert_eq(delivery.outcome, Success)
      assert_eq(delivery.subscription_state, Active)
      assert_true(!delivery.retryable)
    }
    Err(_) => fail("send failed")
  }
  assert_eq(mock.requests.length(), 1)
  assert_eq(mock.requests[0].verb, "POST")
}

///|
async test "send classifies a gone subscription without deleting it" {
  let mock = MockTransport::new([
    Ok({ status: 410, headers: Map([]), body: b"gone", }),
  ])
  let transport : &Transport = mock
  let result = send(
    transport,
    client_test_subscription(),
    None,
    client_test_vapid(),
    SendOptions::new(),
  )
  match result {
    Ok(delivery) => {
      assert_eq(delivery.outcome, SubscriptionGone)
      assert_eq(delivery.subscription_state, Invalid)
      assert_true(!delivery.retryable)
    }
    Err(_) => fail("send failed")
  }
}

///|
async test "transport errors are returned as WebPushError" {
  let mock = MockTransport::new([Err(TransportError::new("connection refused"))])
  let transport : &Transport = mock
  let result = send(
    transport,
    client_test_subscription(),
    None,
    client_test_vapid(),
    SendOptions::new(),
  )
  assert_true(result is Err(TransportError(_)))
}

///|
async test "send_cached reuses the VAPID authorization" {
  let cache = VapidTokenCache::new()
  let mock = MockTransport::new([
    Ok({ status: 201, headers: Map([]), body: b"created", }),
    Ok({ status: 202, headers: Map([]), body: b"accepted", }),
  ])
  let transport : &Transport = mock
  let first = send_cached(
    transport,
    cache,
    client_test_subscription(),
    None,
    client_test_vapid(),
    SendOptions::new(),
  )
  let second = send_cached(
    transport,
    cache,
    client_test_subscription(),
    None,
    client_test_vapid(),
    SendOptions::new(),
  )
  match first {
    Ok(delivery) => assert_eq(delivery.outcome, Success)
    Err(_) => fail("first cached send failed")
  }
  match second {
    Ok(delivery) => assert_eq(delivery.outcome, Success)
    Err(_) => fail("second cached send failed")
  }
  assert_eq(
    mock.requests[0].headers.get("Authorization"),
    mock.requests[1].headers.get("Authorization"),
  )
}
