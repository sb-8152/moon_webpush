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

///|
fn subscription_roundtrip_text(expiration : String) -> String {
  "{" +
  "\"endpoint\":\"https://push.example.net/push/abc\"," +
  "\"expirationTime\":" +
  expiration +
  "," +
  "\"keys\":{" +
  "\"p256dh\":\"BCVxsr7N_eNgVRqvHtD0zTZsEc6-VV-JvLexhqUzORcxaOzi6-AYWXvTBHm4bjyPjs7Vd8pZGH6SRpkNtoIAiw4\"," +
  "\"auth\":\"BTBZMqHH6r4Tts7J_aSIgg\"" +
  "}" +
  "}"
}

///|
test "serialize a subscription and parse it again" {
  for expiration in ["null", "1700000000000"] {
    let text = subscription_roundtrip_text(expiration)
    let subscription = match @moon_webpush.parse_subscription(text) {
      Ok(subscription) => subscription
      Err(_) => fail("expected a valid subscription")
    }
    let serialized = @moon_webpush.serialize_subscription(subscription)
    let reparsed = match @moon_webpush.parse_subscription(serialized) {
      Ok(subscription) => subscription
      Err(_) => fail("serialized subscription must parse again")
    }
    assert_eq(reparsed, subscription)
  }
}

///|
test "check subscription expiration" {
  let expiring = match
    @moon_webpush.parse_subscription(
      subscription_roundtrip_text("1700000000000"),
    ) {
    Ok(subscription) => subscription
    Err(_) => fail("expected a valid subscription")
  }
  assert_true(!expiring.is_expired_at(1699999999999L))
  assert_true(expiring.is_expired_at(1700000000000L))
  assert_true(expiring.is_expired_at(1700000000001L))
  let permanent = match
    @moon_webpush.parse_subscription(subscription_roundtrip_text("null")) {
    Ok(subscription) => subscription
    Err(_) => fail("expected a valid subscription")
  }
  assert_true(!permanent.is_expired_at(1700000000000L))
}
