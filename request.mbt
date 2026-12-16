///|
fn is_topic_char(c : Char) -> Bool {
  c.is_ascii_alphabetic() || c.is_ascii_digit() || c == '-' || c == '_'
}

///|
fn valid_topic(topic : String) -> Bool {
  if topic.length() > 32 {
    return false
  }
  for c in topic {
    if !is_topic_char(c) {
      return false
    }
  }
  true
}

///|
fn urgency_header_value(urgency : Urgency) -> String {
  match urgency {
    VeryLow => "very-low"
    Low => "low"
    Normal => "normal"
    High => "high"
  }
}

///|
pub fn build_request(
  subscription : PushSubscription,
  payload : Bytes?,
  vapid : VapidConfig,
  options : SendOptions,
) -> Result[HttpRequest, WebPushError] {
  if options.ttl < 0 {
    return Err(InvalidRequest("TTL must not be negative"))
  }
  let topic = match options.topic {
    Some(topic) => {
      if !valid_topic(topic) {
        return Err(
          InvalidRequest("Topic must be at most 32 URL-safe base64 characters"),
        )
      }
      Some(topic)
    }
    None => None
  }
  let authorization = match
    build_vapid_authorization(vapid, subscription.endpoint) {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  let headers : Map[String, String] = Map([])
  headers.set("Authorization", authorization)
  headers.set("TTL", options.ttl.to_string())
  headers.set("Urgency", urgency_header_value(options.urgency))
  match topic {
    Some(topic) => headers.set("Topic", topic)
    None => ()
  }
  let body = match payload {
    None => None
    Some(payload) => {
      let encrypted = match
        encrypt_aes128gcm(
          subscription.p256dh[:],
          subscription.auth[:],
          payload[:],
        ) {
        Ok(bytes) => bytes
        Err(error) => return Err(error)
      }
      headers.set("Content-Encoding", "aes128gcm")
      headers.set("Content-Type", "application/octet-stream")
      Some(encrypted)
    }
  }
  Ok({ verb: "POST", url: subscription.endpoint, headers, body, })
}
