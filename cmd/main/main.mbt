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
fn outcome_exit_code(outcome : @webpush.ResponseOutcome) -> Int32 {
  match outcome {
    Success => 0
    SubscriptionGone => 2
    Timeout => 3
    RateLimited => 3
    ServerError => 3
    _ => 4
  }
}

///|
fn request_to_json(request : @webpush.HttpRequest) -> @json.Json {
  let headers : Map[String, @json.Json] = Map([])
  for (key, value) in request.headers {
    headers.set(key, @json.Json::string(value))
  }
  let body = match request.body {
    Some(body) => @json.Json::string(@webpush.base64url_encode(body[:]))
    None => @json.Json::null()
  }
  @json.Json::object(
    Map([
      ("method", @json.Json::string(request.verb)),
      ("url", @json.Json::string(request.url)),
      ("headers", @json.Json::object(headers)),
      ("body", body),
    ]),
  )
}

///|
fn usage() -> Unit {
  println(
    "Usage: set the following environment variables and run this command:",
  )
  println("  WEBPUSH_SUBSCRIPTION      PushSubscription JSON")
  println(
    "  WEBPUSH_VAPID_PRIVATE_KEY VAPID P-256 private key, base64url (32 bytes)",
  )
  println("  WEBPUSH_VAPID_SUBJECT     mailto:... or https://...")
  println("  WEBPUSH_PAYLOAD           optional payload text")
  println("  WEBPUSH_MOCK              1 to use the in-memory mock transport")
  println(
    "  WEBPUSH_DRY_RUN           1 to print the request JSON without sending",
  )
}

///|
async fn main {
  let subscription_text = match @env.get_env_var("WEBPUSH_SUBSCRIPTION") {
    Some(text) => text
    None => {
      usage()
      return
    }
  }
  let private_key_text = match @env.get_env_var("WEBPUSH_VAPID_PRIVATE_KEY") {
    Some(text) => text
    None => {
      usage()
      return
    }
  }
  let subject = match @env.get_env_var("WEBPUSH_VAPID_SUBJECT") {
    Some(text) => text
    None => {
      usage()
      return
    }
  }
  let subscription = match @webpush.parse_subscription(subscription_text) {
    Ok(subscription) => subscription
    Err(error) => {
      println(error_label(error))
      @env.exit(1)
    }
  }
  let private_key = match @webpush.base64url_decode(private_key_text) {
    Ok(bytes) => bytes
    Err(message) => {
      println("invalid WEBPUSH_VAPID_PRIVATE_KEY: " + message)
      @env.exit(1)
    }
  }
  let payload = match @env.get_env_var("WEBPUSH_PAYLOAD") {
    Some(text) => Some(@webpush.utf8_bytes(text))
    None => None
  }
  let dry_run = match @env.get_env_var("WEBPUSH_DRY_RUN") {
    Some("1") => true
    _ => false
  }
  let vapid = @webpush.VapidConfig::new(private_key, subject)
  let options = @webpush.SendOptions::new()
  if dry_run {
    let request = match
      @webpush.build_request(subscription, payload, vapid, options) {
      Ok(request) => request
      Err(error) => {
        println(error_label(error))
        @env.exit(1)
      }
    }
    println(request_to_json(request).stringify())
    return
  }
  let use_mock = match @env.get_env_var("WEBPUSH_MOCK") {
    Some("1") => true
    _ => false
  }
  let mock = @webpush.MockTransport::new([
    Ok({ status: 201, headers: Map([]), body: b"mock push accepted", }),
  ])
  let native = @transport_native.NativeHttpTransport::new()
  let transport : &@webpush.Transport = if use_mock {
    let value : &@webpush.Transport = mock
    value
  } else {
    let value : &@webpush.Transport = native
    value
  }
  let result = @webpush.send(transport, subscription, payload, vapid, options)
  match result {
    Ok(delivery) => {
      println("status=\{delivery.status}")
      println("outcome=\{outcome_label(delivery.outcome)}")
      println("retryable=\{delivery.retryable}")
      println("subscription=\{state_label(delivery.subscription_state)}")
      if delivery.retry_after is Some(hint) {
        println("retry-after=\{hint.raw}")
      }
      let exit_code = outcome_exit_code(delivery.outcome)
      if exit_code != 0 {
        @env.exit(exit_code)
      }
    }
    Err(error) => {
      println(error_label(error))
      @env.exit(1)
    }
  }
}
