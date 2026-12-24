///|
fn batch_test_decode(text : String) -> Bytes {
  match base64url_decode(text) {
    Ok(bytes) => bytes
    Err(_) => abort("invalid base64url fixture")
  }
}

///|
fn batch_test_subscription() -> PushSubscription {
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
fn batch_test_vapid() -> VapidConfig {
  VapidConfig::new(
    batch_test_decode("yfWPiYE-n46HLnH0KqZOF1fJJU3MYrct3AELtAQ-oRw"),
    "mailto:test@example.com",
  )
}

///|
fn batch_test_item() -> BatchItem {
  BatchItem::new(batch_test_subscription(), batch_test_vapid())
}

///|
async test "batch reports per-item results and summary counts" {
  let mock = MockTransport::new([
    Ok({ status: 201, headers: Map([]), body: b"created", }),
    Ok({ status: 410, headers: Map([]), body: b"gone", }),
    Err(TransportError::new("connection refused")),
  ])
  let transport : &Transport = mock
  let settings = { vapid_cache: None, retry_policy: None, max_concurrency: 1, }
  let result = send_batch(
    transport,
    [batch_test_item(), batch_test_item(), batch_test_item()],
    settings,
  )
  assert_eq(result.results.length(), 3)
  assert_eq(result.results[0].index, 0)
  assert_eq(result.results[1].index, 1)
  assert_eq(result.results[2].index, 2)
  assert_eq(result.success_count(), 1)
  assert_eq(result.failure_count(), 2)
  assert_eq(result.subscription_gone_count(), 1)
  assert_eq(result.retryable_count(), 0)
  match result.results[0].result {
    Ok(delivery) => assert_eq(delivery.outcome, Success)
    Err(_) => fail("first item should succeed")
  }
  match result.results[1].result {
    Ok(delivery) => assert_eq(delivery.outcome, SubscriptionGone)
    Err(_) => fail("second item should be a gone subscription")
  }
  match result.results[2].result {
    Ok(_) => fail("third item should be a transport error")
    Err(_) => ()
  }
}

///|
async test "batch combines VAPID cache and retry policy" {
  let cache = VapidTokenCache::new()
  let mock = MockTransport::new([
    Ok({ status: 503, headers: Map([]), body: b"try later", }),
    Ok({ status: 201, headers: Map([]), body: b"created", }),
    Ok({ status: 201, headers: Map([]), body: b"created", }),
  ])
  let transport : &Transport = mock
  let settings = {
    vapid_cache: Some(cache),
    retry_policy: Some({
      max_attempts: 3,
      base_delay_ms: 0UL,
      max_delay_ms: 0UL,
      respect_retry_after: true,
      jitter_ms: 0UL,
    }),
    max_concurrency: 1,
  }
  let result = send_batch(
    transport,
    [batch_test_item(), batch_test_item()],
    settings,
  )
  assert_eq(result.success_count(), 2)
  assert_eq(result.failure_count(), 0)
  assert_eq(mock.requests.length(), 3)
  assert_eq(
    mock.requests[0].headers.get("Authorization"),
    mock.requests[1].headers.get("Authorization"),
  )
  assert_eq(
    mock.requests[1].headers.get("Authorization"),
    mock.requests[2].headers.get("Authorization"),
  )
}

///|
async test "batch isolates per-item VAPID credentials" {
  let other_pair = match VapidKeyPair::generate() {
    Ok(pair) => pair
    Err(_) => abort("failed to generate a test VAPID key")
  }
  let other = BatchItem::new(
    batch_test_subscription(),
    other_pair.config("mailto:test@example.com"),
  )
  let mock = MockTransport::new([
    Ok({ status: 201, headers: Map([]), body: b"created", }),
    Ok({ status: 201, headers: Map([]), body: b"created", }),
  ])
  let transport : &Transport = mock
  let settings = { vapid_cache: None, retry_policy: None, max_concurrency: 1, }
  let result = send_batch(transport, [batch_test_item(), other], settings)
  assert_eq(result.success_count(), 2)
  assert_true(
    mock.requests[0].headers.get("Authorization") !=
    mock.requests[1].headers.get("Authorization"),
  )
}

///|
struct BatchConcurrencyTransport {
  mut current : Int32
  mut peak : Int32
}

///|
pub impl Transport for BatchConcurrencyTransport with fn send(self, _request) {
  self.current = self.current + 1
  if self.current > self.peak {
    self.peak = self.current
  }
  @async.sleep(20)
  self.current = self.current - 1
  Ok({ status: 201, headers: Map([]), body: b"created", })
}

///|
async test "batch respects max_concurrency" {
  let transport_value = BatchConcurrencyTransport::{ current: 0, peak: 0, }
  let transport : &Transport = transport_value
  let settings = { vapid_cache: None, retry_policy: None, max_concurrency: 2, }
  let result = send_batch(
    transport,
    [batch_test_item(), batch_test_item(), batch_test_item(), batch_test_item()],
    settings,
  )
  assert_eq(result.success_count(), 4)
  assert_eq(result.results[0].index, 0)
  assert_eq(result.results[1].index, 1)
  assert_eq(result.results[2].index, 2)
  assert_eq(result.results[3].index, 3)
  assert_eq(transport_value.peak, 2)
}
