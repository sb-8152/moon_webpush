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
