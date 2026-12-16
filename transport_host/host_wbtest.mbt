///|
async test "callback transport delegates to the host handler" {
  let transport = CallbackTransport::new(fn(
    request,
  ) -> Result[@webpush.HttpResponse, @webpush.TransportError] {
    Ok({
      status: 202,
      headers: Map([]),
      body: @webpush.utf8_bytes(request.url),
    })
  })
  let transport : &@webpush.Transport = transport
  let request : @webpush.HttpRequest = {
    verb: "POST",
    url: "https://push.example.net/push/abc",
    headers: Map([]),
    body: None,
  }
  let result = transport.send(request)
  match result {
    Ok(response) => {
      assert_eq(response.status, 202)
      assert_eq(@webpush.utf8_bytes(request.url), response.body)
    }
    Err(_) => fail("callback transport failed")
  }
}
