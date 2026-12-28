///|
fn outcome_label(outcome : @webpush.ResponseOutcome) -> String {
  match outcome {
    Success => "success"
    InvalidRequest => "invalid-request"
    VapidRejected => "vapid-rejected"
    SubscriptionNotFound => "subscription-not-found"
    Timeout => "timeout"
    SubscriptionGone => "subscription-gone"
    PayloadTooLarge => "payload-too-large"
    RateLimited => "rate-limited"
    ServerError => "server-error"
    Unexpected => "unexpected"
  }
}

///|
fn state_label(state : @webpush.SubscriptionState) -> String {
  match state {
    Active => "active"
    Invalid => "invalid"
    Unknown => "unknown"
  }
}

///|
fn error_label(error : @webpush.WebPushError) -> String {
  match error {
    InvalidSubscription(message) => "invalid subscription: " + message
    InvalidRequest(message) => "invalid request: " + message
    InvalidVapid(message) => "invalid VAPID: " + message
    CryptoError(message) => "crypto error: " + message
    TransportError(error) => "transport error: " + error.message
  }
}

///|
async fn main {
  let subscription_json = "{" +
    "\"endpoint\":\"https://push.example.net/push/abc\"," +
    "\"expirationTime\":null," +
    "\"keys\":{" +
    "\"p256dh\":\"BCVxsr7N_eNgVRqvHtD0zTZsEc6-VV-JvLexhqUzORcxaOzi6-AYWXvTBHm4bjyPjs7Vd8pZGH6SRpkNtoIAiw4\"," +
    "\"auth\":\"BTBZMqHH6r4Tts7J_aSIgg\"" +
    "}" +
    "}"
  let subscription = match @webpush.parse_subscription(subscription_json) {
    Ok(subscription) => subscription
    Err(_) => abort("invalid example subscription")
  }
  let private_key = match
    @webpush.base64url_decode("yfWPiYE-n46HLnH0KqZOF1fJJU3MYrct3AELtAQ-oRw") {
    Ok(bytes) => bytes
    Err(_) => abort("invalid example VAPID key")
  }
  let vapid = @webpush.VapidConfig::new(private_key, "mailto:test@example.com")
  let payload_item : @webpush.BatchItem = {
    subscription,
    vapid,
    payload: Some(@webpush.utf8_bytes("hello from a batch")),
    options: @webpush.SendOptions::new(),
  }
  let mock = @webpush.MockTransport::new([
    Ok({ status: 201, headers: Map([]), body: b"created", }),
    Ok({ status: 410, headers: Map([]), body: b"gone", }),
    Err(@webpush.TransportError::new("simulated transport failure")),
  ])
  let transport : &@webpush.Transport = mock
  let settings : @webpush.BatchSendOptions = {
    vapid_cache: Some(@webpush.VapidTokenCache::new()),
    retry_policy: None,
    max_concurrency: 1,
  }
  let result = @webpush.send_batch(
    transport,
    [
      payload_item,
      @webpush.BatchItem::new(subscription, vapid),
      @webpush.BatchItem::new(subscription, vapid),
    ],
    settings,
  )
  println("success=\{result.success_count()}")
  println("failure=\{result.failure_count()}")
  println("subscription_gone=\{result.subscription_gone_count()}")
  println("retryable=\{result.retryable_count()}")
  for item in result.results {
    match item.result {
      Ok(delivery) =>
        println(
          "item[\{item.index}]=outcome=\{outcome_label(delivery.outcome)} status=\{delivery.status} state=\{state_label(delivery.subscription_state)}",
        )
      Err(error) => println("item[\{item.index}]=error=\{error_label(error)}")
    }
  }
}
