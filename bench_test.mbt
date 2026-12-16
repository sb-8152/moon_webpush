///|
fn bench_subscription() -> @moon_webpush.PushSubscription {
  let text = "{" +
    "\"endpoint\":\"https://push.example.net/push/abc\"," +
    "\"expirationTime\":null," +
    "\"keys\":{" +
    "\"p256dh\":\"BCVxsr7N_eNgVRqvHtD0zTZsEc6-VV-JvLexhqUzORcxaOzi6-AYWXvTBHm4bjyPjs7Vd8pZGH6SRpkNtoIAiw4\"," +
    "\"auth\":\"BTBZMqHH6r4Tts7J_aSIgg\"" +
    "}" +
    "}"
  match @moon_webpush.parse_subscription(text) {
    Ok(subscription) => subscription
    Err(_) => abort("invalid benchmark subscription")
  }
}

///|
fn bench_vapid() -> @moon_webpush.VapidConfig {
  let key = match
    @moon_webpush.base64url_decode(
      "yfWPiYE-n46HLnH0KqZOF1fJJU3MYrct3AELtAQ-oRw",
    ) {
    Ok(bytes) => bytes
    Err(_) => abort("invalid benchmark VAPID key")
  }
  @moon_webpush.VapidConfig::new(key, "mailto:test@example.com")
}

///|
test "bench VAPID and request construction" (it : @bench.T) {
  let subscription = bench_subscription()
  let vapid = bench_vapid()
  let options = @moon_webpush.SendOptions::new()
  it.bench(() => {
    ignore(@moon_webpush.build_request(subscription, None, vapid, options))
  })
}

///|
test "bench encrypted request construction" (it : @bench.T) {
  let subscription = bench_subscription()
  let vapid = bench_vapid()
  let options = @moon_webpush.SendOptions::new()
  let payload = @moon_webpush.utf8_bytes("benchmark payload")
  it.bench(() => {
    ignore(
      @moon_webpush.build_request(subscription, Some(payload), vapid, options),
    )
  })
}

///|
test "bench response classification" (it : @bench.T) {
  let response : @moon_webpush.HttpResponse = {
    status: 201,
    headers: Map([]),
    body: b"",
  }
  it.bench(() => ignore(@moon_webpush.classify_response(response)))
}
