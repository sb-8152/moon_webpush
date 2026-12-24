///|
fn retry_test_decode(text : String) -> Bytes {
  match base64url_decode(text) {
    Ok(bytes) => bytes
    Err(_) => abort("invalid base64url fixture")
  }
}

///|
fn retry_test_subscription() -> PushSubscription {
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
fn retry_test_vapid() -> VapidConfig {
  VapidConfig::new(
    retry_test_decode("yfWPiYE-n46HLnH0KqZOF1fJJU3MYrct3AELtAQ-oRw"),
    "mailto:test@example.com",
  )
}

///|
fn retry_test_policy() -> RetryPolicy {
  {
    max_attempts: 3,
    base_delay_ms: 500UL,
    max_delay_ms: 30000UL,
    respect_retry_after: true,
    jitter_ms: 0UL,
  }
}

///|
test "retry delay respects Retry-After and caps exponential backoff" {
  let headers : Map[String, String] = Map([])
  headers.set("Retry-After", "2")
  let limited = classify_response({ status: 429, headers, body: b"", })
  let policy = retry_test_policy()
  assert_eq(retry_delay_ms(limited, 1, policy, 1700000000000UL), 2000UL)
  let transient = classify_response({
    status: 503,
    headers: Map([]),
    body: b"",
  })
  assert_eq(retry_delay_ms(transient, 1, policy, 1700000000000UL), 500UL)
  assert_eq(retry_delay_ms(transient, 2, policy, 1700000000000UL), 1000UL)
  let capped_policy = {
    max_attempts: 3,
    base_delay_ms: 500UL,
    max_delay_ms: 600UL,
    respect_retry_after: true,
    jitter_ms: 0UL,
  }
  assert_eq(retry_delay_ms(transient, 2, capped_policy, 1700000000000UL), 600UL)
}

///|
test "retry delay applies bounded jitter to exponential backoff" {
  let transient = classify_response({
    status: 503,
    headers: Map([]),
    body: b"",
  })
  let policy = {
    max_attempts: 3,
    base_delay_ms: 500UL,
    max_delay_ms: 30000UL,
    respect_retry_after: true,
    jitter_ms: 100UL,
  }
  for _ in 0..<20 {
    let delay = retry_delay_ms(transient, 1, policy, 1700000000000UL)
    assert_true(delay >= 500UL)
    assert_true(delay <= 600UL)
  }
}

///|
test "retry delay parses HTTP-date Retry-After values" {
  let policy = retry_test_policy()
  let before = 784111772000UL
  for
    value in [
      "Sun, 06 Nov 1994 08:49:37 GMT", "Sunday, 06-Nov-94 08:49:37 GMT", "Sun Nov  6 08:49:37 1994",
    ] {
    let headers : Map[String, String] = Map([])
    headers.set("Retry-After", value)
    let result = classify_response({ status: 429, headers, body: b"", })
    assert_eq(retry_delay_ms(result, 1, policy, before), 5000UL)
  }
  let headers : Map[String, String] = Map([])
  headers.set("Retry-After", "Sun, 06 Nov 1994 08:49:37 GMT")
  let past = classify_response({ status: 429, headers, body: b"", })
  assert_eq(retry_delay_ms(past, 1, policy, 784111778000UL), 0UL)
  headers.set("Retry-After", "not a date")
  let invalid = classify_response({ status: 429, headers, body: b"", })
  assert_eq(retry_delay_ms(invalid, 1, policy, before), 500UL)
}

///|
async test "send_with_retry retries transient responses" {
  let mock = MockTransport::new([
    Ok({ status: 503, headers: Map([]), body: b"try later", }),
    Ok({ status: 201, headers: Map([]), body: b"accepted", }),
  ])
  let transport : &Transport = mock
  let policy = {
    max_attempts: 3,
    base_delay_ms: 0UL,
    max_delay_ms: 0UL,
    respect_retry_after: true,
    jitter_ms: 0UL,
  }
  let result = send_with_retry(
    transport,
    retry_test_subscription(),
    None,
    retry_test_vapid(),
    SendOptions::new(),
    policy,
  )
  match result {
    Ok(delivery) => {
      assert_eq(delivery.outcome, Success)
      assert_eq(mock.requests.length(), 2)
    }
    Err(_) => fail("retry send failed")
  }
}

///|
async test "retry respects TTL zero" {
  let mock = MockTransport::new([
    Ok({ status: 503, headers: Map([]), body: b"try later", }),
    Ok({ status: 201, headers: Map([]), body: b"accepted", }),
  ])
  let transport : &Transport = mock
  let policy = {
    max_attempts: 3,
    base_delay_ms: 0UL,
    max_delay_ms: 0UL,
    respect_retry_after: true,
    jitter_ms: 0UL,
  }
  let options = { ttl: 0, urgency: Normal, topic: None, allowed_hosts: None, }
  let result = send_with_retry(
    transport,
    retry_test_subscription(),
    None,
    retry_test_vapid(),
    options,
    policy,
  )
  match result {
    Ok(delivery) => {
      assert_eq(delivery.outcome, ServerError)
      assert_eq(mock.requests.length(), 1)
    }
    Err(_) => fail("retry send failed")
  }
}

///|
async test "retry stops after max attempts and does not retry 400" {
  let mock = MockTransport::new([
    Ok({ status: 503, headers: Map([]), body: b"one", }),
    Ok({ status: 503, headers: Map([]), body: b"two", }),
    Ok({ status: 503, headers: Map([]), body: b"three", }),
    Ok({ status: 201, headers: Map([]), body: b"unused", }),
  ])
  let transport : &Transport = mock
  let policy = {
    max_attempts: 3,
    base_delay_ms: 0UL,
    max_delay_ms: 0UL,
    respect_retry_after: true,
    jitter_ms: 0UL,
  }
  let result = send_with_retry(
    transport,
    retry_test_subscription(),
    None,
    retry_test_vapid(),
    SendOptions::new(),
    policy,
  )
  match result {
    Ok(delivery) => {
      assert_eq(delivery.outcome, ServerError)
      assert_eq(mock.requests.length(), 3)
    }
    Err(_) => fail("retry send failed")
  }
  let mock2 = MockTransport::new([
    Ok({ status: 400, headers: Map([]), body: b"bad", }),
    Ok({ status: 201, headers: Map([]), body: b"unused", }),
  ])
  let transport2 : &Transport = mock2
  let result2 = send_with_retry(
    transport2,
    retry_test_subscription(),
    None,
    retry_test_vapid(),
    SendOptions::new(),
    policy,
  )
  match result2 {
    Ok(delivery) => {
      assert_eq(delivery.outcome, InvalidRequest)
      assert_eq(mock2.requests.length(), 1)
    }
    Err(_) => fail("retry send failed")
  }
}

///|
async test "retry handles a 429 with zero Retry-After" {
  let headers : Map[String, String] = Map([])
  headers.set("Retry-After", "0")
  let mock = MockTransport::new([
    Ok({ status: 429, headers, body: b"slow down", }),
    Ok({ status: 202, headers: Map([]), body: b"accepted", }),
  ])
  let transport : &Transport = mock
  let policy = {
    max_attempts: 3,
    base_delay_ms: 0UL,
    max_delay_ms: 0UL,
    respect_retry_after: true,
    jitter_ms: 0UL,
  }
  let result = send_with_retry(
    transport,
    retry_test_subscription(),
    None,
    retry_test_vapid(),
    SendOptions::new(),
    policy,
  )
  match result {
    Ok(delivery) => {
      assert_eq(delivery.outcome, Success)
      assert_eq(mock.requests.length(), 2)
    }
    Err(_) => fail("retry send failed")
  }
}

///|
async test "cached retry reuses VAPID authorization" {
  let cache = VapidTokenCache::new()
  let mock = MockTransport::new([
    Ok({ status: 503, headers: Map([]), body: b"try later", }),
    Ok({ status: 201, headers: Map([]), body: b"accepted", }),
  ])
  let transport : &Transport = mock
  let policy = {
    max_attempts: 3,
    base_delay_ms: 0UL,
    max_delay_ms: 0UL,
    respect_retry_after: true,
    jitter_ms: 0UL,
  }
  let result = send_cached_with_retry(
    transport,
    cache,
    retry_test_subscription(),
    None,
    retry_test_vapid(),
    SendOptions::new(),
    policy,
  )
  match result {
    Ok(delivery) => assert_eq(delivery.outcome, Success)
    Err(_) => fail("cached retry send failed")
  }
  assert_eq(mock.requests.length(), 2)
  assert_eq(
    mock.requests[0].headers.get("Authorization"),
    mock.requests[1].headers.get("Authorization"),
  )
}
