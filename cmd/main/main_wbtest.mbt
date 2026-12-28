///|
test "map delivery outcomes to CLI exit codes" {
  assert_eq(outcome_exit_code(@webpush.Success), 0)
  assert_eq(outcome_exit_code(@webpush.SubscriptionGone), 2)
  assert_eq(outcome_exit_code(@webpush.Timeout), 3)
  assert_eq(outcome_exit_code(@webpush.RateLimited), 3)
  assert_eq(outcome_exit_code(@webpush.ServerError), 3)
  assert_eq(outcome_exit_code(@webpush.InvalidRequest), 4)
  assert_eq(outcome_exit_code(@webpush.VapidRejected), 4)
  assert_eq(outcome_exit_code(@webpush.SubscriptionNotFound), 4)
}

///|
test "serialize a request for dry-run output" {
  let headers : Map[String, String] = Map([])
  headers.set("X-Test", "yes")
  let request : @webpush.HttpRequest = {
    verb: "POST",
    url: "https://push.example.net/push/abc",
    headers,
    body: Some(b"hello"),
  }
  let text = request_to_json(request).stringify()
  assert_true(text.contains("\"method\":\"POST\""))
  assert_true(text.contains("\"X-Test\":\"yes\""))
  assert_true(text.contains("\"body\":\"aGVsbG8\""))
  let no_body : @webpush.HttpRequest = {
    verb: "POST",
    url: "https://push.example.net/push/abc",
    headers: Map([]),
    body: None,
  }
  assert_true(request_to_json(no_body).stringify().contains("\"body\":null"))
}
