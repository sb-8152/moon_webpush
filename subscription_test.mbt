///|
test "parse a browser PushSubscription" {
  let text = "{" +
    "\"endpoint\":\"https://push.example.net/push/abc\"," +
    "\"expirationTime\":null," +
    "\"keys\":{" +
    "\"p256dh\":\"BCVxsr7N_eNgVRqvHtD0zTZsEc6-VV-JvLexhqUzORcxaOzi6-AYWXvTBHm4bjyPjs7Vd8pZGH6SRpkNtoIAiw4\"," +
    "\"auth\":\"BTBZMqHH6r4Tts7J_aSIgg\"" +
    "}" +
    "}"
  match @moon_webpush.parse_subscription(text) {
    Ok(subscription) => {
      assert_eq(subscription.endpoint, "https://push.example.net/push/abc")
      assert_eq(subscription.p256dh.length(), 65)
      assert_eq(subscription.auth.length(), 16)
      assert_true(subscription.expiration_time is None)
    }
    Err(_) => fail("expected a valid subscription")
  }
}

///|
test "reject non-https endpoints" {
  let text = "{" +
    "\"endpoint\":\"http://push.example.net/push/abc\"," +
    "\"expirationTime\":null," +
    "\"keys\":{" +
    "\"p256dh\":\"BCVxsr7N_eNgVRqvHtD0zTZsEc6-VV-JvLexhqUzORcxaOzi6-AYWXvTBHm4bjyPjs7Vd8pZGH6SRpkNtoIAiw4\"," +
    "\"auth\":\"BTBZMqHH6r4Tts7J_aSIgg\"" +
    "}" +
    "}"
  match @moon_webpush.parse_subscription(text) {
    Ok(_) => fail("http endpoint must be rejected")
    Err(_) => ()
  }
}

///|
test "reject a malformed auth secret" {
  let text = "{" +
    "\"endpoint\":\"https://push.example.net/push/abc\"," +
    "\"expirationTime\":null," +
    "\"keys\":{" +
    "\"p256dh\":\"BCVxsr7N_eNgVRqvHtD0zTZsEc6-VV-JvLexhqUzORcxaOzi6-AYWXvTBHm4bjyPjs7Vd8pZGH6SRpkNtoIAiw4\"," +
    "\"auth\":\"AAAA\"" +
    "}" +
    "}"
  match @moon_webpush.parse_subscription(text) {
    Ok(_) => fail("short auth secret must be rejected")
    Err(_) => ()
  }
}

///|
test "reject an off-curve p256dh" {
  let text = "{" +
    "\"endpoint\":\"https://push.example.net/push/abc\"," +
    "\"expirationTime\":null," +
    "\"keys\":{" +
    "\"p256dh\":\"AAAA\"," +
    "\"auth\":\"BTBZMqHH6r4Tts7J_aSIgg\"" +
    "}" +
    "}"
  match @moon_webpush.parse_subscription(text) {
    Ok(_) => fail("invalid p256dh must be rejected")
    Err(_) => ()
  }
}

///|
test "parse expirationTime" {
  let text = "{" +
    "\"endpoint\":\"https://push.example.net/push/abc\"," +
    "\"expirationTime\":1700000000000," +
    "\"keys\":{" +
    "\"p256dh\":\"BCVxsr7N_eNgVRqvHtD0zTZsEc6-VV-JvLexhqUzORcxaOzi6-AYWXvTBHm4bjyPjs7Vd8pZGH6SRpkNtoIAiw4\"," +
    "\"auth\":\"BTBZMqHH6r4Tts7J_aSIgg\"" +
    "}" +
    "}"
  match @moon_webpush.parse_subscription(text) {
    Ok(subscription) =>
      assert_eq(subscription.expiration_time, Some(1700000000000L))
    Err(_) => fail("expected a valid subscription")
  }
}
