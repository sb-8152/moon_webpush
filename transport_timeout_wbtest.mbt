///|
struct SlowTransport {}

///|
pub impl Transport for SlowTransport with fn send(_self, _request) {
  @async.sleep(100)
  Ok({ status: 201, headers: Map([]), body: b"late", })
}

///|
async test "timeout transport returns a transport error" {
  let slow = SlowTransport::{ }
  let inner : &Transport = slow
  let timeout = TimeoutTransport::new(inner, 5)
  let transport : &Transport = timeout
  let request : HttpRequest = {
    verb: "POST",
    url: "https://push.example.net/push/abc",
    headers: Map([]),
    body: None,
  }
  let result = transport.send(request)
  assert_true(result is Err(_))
}

///|
async test "timeout transport returns a fast response" {
  let mock = MockTransport::new([
    Ok({ status: 201, headers: Map([]), body: b"ok", }),
  ])
  let inner : &Transport = mock
  let timeout = TimeoutTransport::new(inner, 1000)
  let transport : &Transport = timeout
  let request : HttpRequest = {
    verb: "POST",
    url: "https://push.example.net/push/abc",
    headers: Map([]),
    body: None,
  }
  match transport.send(request) {
    Ok(response) => assert_eq(response.status, 201)
    Err(_) => fail("timeout transport failed a fast request")
  }
}
