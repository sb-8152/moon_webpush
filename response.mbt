///|
pub fn classify_response(response : HttpResponse) -> DeliveryResult {
  let status = response.status
  let outcome = if status >= 200 && status < 300 {
    Success
  } else if status == 400 {
    InvalidRequest
  } else if status == 401 || status == 403 {
    VapidRejected
  } else if status == 404 {
    SubscriptionNotFound
  } else if status == 408 {
    Timeout
  } else if status == 410 {
    SubscriptionGone
  } else if status == 413 {
    PayloadTooLarge
  } else if status == 429 {
    RateLimited
  } else if status >= 500 && status < 600 {
    ServerError
  } else {
    Unexpected
  }
  let subscription_state = if status >= 200 && status < 300 {
    Active
  } else if status == 404 || status == 410 {
    Invalid
  } else {
    Unknown
  }
  let retryable = status == 408 ||
    status == 429 ||
    (status >= 500 && status < 600)
  let retry_after = match header_value(response.headers, "retry-after") {
    Some(raw) => Some(parse_retry_after(raw))
    None => None
  }
  let body_excerpt = if response.body.length() > 0 {
    Some(excerpt(response.body))
  } else {
    None
  }
  { status, outcome, retryable, retry_after, subscription_state, body_excerpt, }
}

///|
fn header_value(headers : Map[String, String], name : String) -> String? {
  match headers.get(name) {
    Some(value) => Some(value)
    None => {
      for key, value in headers {
        if key.to_lower() == name {
          return Some(value)
        }
      }
      None
    }
  }
}

///|
fn parse_retry_after(raw : String) -> RetryHint {
  let trimmed = raw.trim()
  let mut seconds = 0
  let mut valid = trimmed.length() > 0
  for c in trimmed {
    if c.is_ascii_digit() {
      seconds = seconds * 10 + c.to_int() - '0'.to_int()
    } else {
      valid = false
      break
    }
  }
  if valid {
    { raw, seconds: Some(seconds), }
  } else {
    { raw, seconds: None, }
  }
}
