///|
fn state_label(state : @webpush.SubscriptionState) -> String {
  match state {
    Active => "active"
    Invalid => "invalid"
    Unknown => "unknown"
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
  let mock = @webpush.MockTransport::new([
    Ok({ status: 201, headers: Map([]), body: b"mock push accepted", }),
  ])
  let transport : &@webpush.Transport = mock
  let result = @webpush.send(
    transport,
    subscription,
    Some(@webpush.utf8_bytes("hello from moon_webpush")),
    @webpush.VapidConfig::new(private_key, "mailto:test@example.com"),
    @webpush.SendOptions::new(),
  )
  match result {
    Ok(delivery) => {
      println("status=\{delivery.status}")
      println("retryable=\{delivery.retryable}")
      println("subscription=\{state_label(delivery.subscription_state)}")
    }
    Err(_) => abort("example send failed")
  }
}
