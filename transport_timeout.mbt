///|
/// Wraps another transport and cancels its operation after a timeout.
///
/// Callers can also cancel the enclosing async task through the normal
/// MoonBit async cancellation mechanism.
pub struct TimeoutTransport {
  inner : &Transport
  timeout_ms : Int32
}

///|
pub fn TimeoutTransport::new(
  inner : &Transport,
  timeout_ms : Int32,
) -> TimeoutTransport {
  { inner, timeout_ms, }
}

///|
pub impl Transport for TimeoutTransport with fn send(self, request) {
  let result = @async.with_timeout_opt(self.timeout_ms, async fn() -> Result[
    HttpResponse,
    TransportError,
  ] {
    self.inner.send(request)
  })
  match result {
    Some(result) => result
    None => {
      let error = TransportError::new("transport timed out")
      Err(error)
    }
  }
}
