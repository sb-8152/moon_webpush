///|
test "classify response statuses" {
  let cases : Array[(Int32, ResponseOutcome, Bool, SubscriptionState)] = [
    (201, Success, false, Active),
    (202, Success, false, Active),
    (400, InvalidRequest, false, Unknown),
    (401, VapidRejected, false, Unknown),
    (403, VapidRejected, false, Unknown),
    (404, SubscriptionNotFound, false, Invalid),
    (408, Timeout, true, Unknown),
    (410, SubscriptionGone, false, Invalid),
    (413, PayloadTooLarge, false, Unknown),
    (429, RateLimited, true, Unknown),
    (503, ServerError, true, Unknown),
    (302, Unexpected, false, Unknown),
  ]
  for case in cases {
    let (status, outcome, retryable, state) = case
    let result = classify_response({ status, headers: Map([]), body: b"", })
    assert_eq(result.outcome, outcome)
    assert_eq(result.retryable, retryable)
    assert_eq(result.subscription_state, state)
  }
}

///|
test "parse Retry-After seconds and preserve the raw value" {
  let headers : Map[String, String] = Map([])
  headers.set("Retry-After", "120")
  let result = classify_response({ status: 429, headers, body: b"slow down", })
  assert_eq(result.outcome, RateLimited)
  assert_true(result.retryable)
  assert_true(result.retry_after is Some({ raw: "120", seconds: Some(120), }))
  assert_true(result.body_excerpt is Some("slow down"))
}

///|
test "preserve an HTTP-date Retry-After as a raw hint" {
  let headers : Map[String, String] = Map([])
  headers.set("retry-after", "Wed, 21 Oct 2015 07:28:00 GMT")
  let result = classify_response({ status: 503, headers, body: b"", })
  assert_eq(result.outcome, ServerError)
  assert_true(
    result.retry_after
    is Some({ raw: "Wed, 21 Oct 2015 07:28:00 GMT", seconds: None, }),
  )
  assert_true(result.body_excerpt is None)
}
