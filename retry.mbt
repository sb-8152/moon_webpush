///|
/// Opt-in retry policy for transient Push Service responses.
///
/// `max_attempts` includes the initial request. The policy is intentionally
/// not enabled by `send`; callers choose it explicitly.
pub struct RetryPolicy {
  max_attempts : Int32
  base_delay_ms : UInt64
  max_delay_ms : UInt64
  respect_retry_after : Bool
  jitter_ms : UInt64
}

///|
pub fn RetryPolicy::new() -> RetryPolicy {
  {
    max_attempts: 3,
    base_delay_ms: 500UL,
    max_delay_ms: 30000UL,
    respect_retry_after: true,
    jitter_ms: 100UL,
  }
}

///|
fn retry_delay_ms(
  result : DeliveryResult,
  attempt : Int32,
  policy : RetryPolicy,
  now_ms : UInt64,
) -> UInt64 {
  if policy.respect_retry_after {
    match result.retry_after {
      Some(hint) => {
        match hint.seconds {
          Some(seconds) => return seconds.to_uint64() * 1000UL
          None => ()
        }
        match parse_http_date_seconds(hint.raw) {
          Some(seconds) => {
            let now_seconds = now_ms / 1000UL
            let target = seconds.reinterpret_as_uint64()
            if target > now_seconds {
              return (target - now_seconds) * 1000UL
            } else {
              return 0UL
            }
          }
          None => ()
        }
      }
      None => ()
    }
  }
  let mut delay = policy.base_delay_ms
  for i = 1; i < attempt; i = i + 1 {
    if delay >= policy.max_delay_ms / 2UL {
      delay = policy.max_delay_ms
      break
    }
    delay = delay * 2UL
  }
  let delay = if delay > policy.max_delay_ms {
    policy.max_delay_ms
  } else {
    delay
  }
  if policy.jitter_ms == 0UL {
    delay
  } else {
    delay + @random.uint64(limit=policy.jitter_ms + 1UL)
  }
}

///|
async fn send_with_retry_impl(
  transport : &Transport,
  cache : VapidTokenCache?,
  subscription : PushSubscription,
  payload : Bytes?,
  vapid : VapidConfig,
  options : SendOptions,
  policy : RetryPolicy,
) -> Result[DeliveryResult, WebPushError] {
  let max_attempts = if policy.max_attempts < 1 {
    1
  } else {
    policy.max_attempts
  }
  let started = @env.now()
  let ttl_ms = options.ttl.to_uint64() * 1000UL
  let mut last : DeliveryResult? = None
  for attempt = 1; attempt <= max_attempts; attempt = attempt + 1 {
    let result = match cache {
      Some(cache) =>
        send_cached(transport, cache, subscription, payload, vapid, options)
      None => send(transport, subscription, payload, vapid, options)
    }
    match result {
      Err(error) => return Err(error)
      Ok(delivery) => {
        last = Some(delivery)
        if !delivery.retryable || attempt == max_attempts {
          break
        }
        let delay = retry_delay_ms(delivery, attempt, policy, @env.now())
        let elapsed = @env.now() - started
        if elapsed + delay >= ttl_ms {
          break
        }
        if delay > 0UL {
          if delay > 0x7FFF_FFFFUL {
            break
          }
          @async.sleep(delay.to_int())
        }
      }
    }
  }
  match last {
    Some(delivery) => Ok(delivery)
    None => {
      let error = TransportError::new("retry policy made no attempt")
      Err(TransportError(error))
    }
  }
}

///|
/// Sends a request and retries transient responses according to the policy.
/// Only 408, 429, and 5xx are retried. Retry waits never exceed the message TTL.
pub async fn send_with_retry(
  transport : &Transport,
  subscription : PushSubscription,
  payload : Bytes?,
  vapid : VapidConfig,
  options : SendOptions,
  policy : RetryPolicy,
) -> Result[DeliveryResult, WebPushError] {
  send_with_retry_impl(
    transport,
    None,
    subscription,
    payload,
    vapid,
    options,
    policy,
  )
}

///|
/// Variant of `send_with_retry` that reuses a caller-owned VAPID token cache.
pub async fn send_cached_with_retry(
  transport : &Transport,
  cache : VapidTokenCache,
  subscription : PushSubscription,
  payload : Bytes?,
  vapid : VapidConfig,
  options : SendOptions,
  policy : RetryPolicy,
) -> Result[DeliveryResult, WebPushError] {
  send_with_retry_impl(
    transport,
    Some(cache),
    subscription,
    payload,
    vapid,
    options,
    policy,
  )
}
