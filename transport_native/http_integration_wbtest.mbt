///|
#cfg(any(target="native", target="wasm"))
async test "native transport sends over a local HTTP server" {
  let methods : Array[String] = []
  let paths : Array[String] = []
  let request_headers : Array[String] = []
  let bodies : Array[Bytes] = []
  let server = @http.Server(@socket.Addr::parse("127.0.0.1:0"))
  let port = server.local_addr().port
  @async.with_task_group <| group => {
    group.spawn_bg(no_wait=true) <| () => {
      server.run_forever() <| ((request, conn) => {
        methods.push(request.meth.to_string())
        paths.push(request.path)
        request_headers.push(
          request.headers.get("X-Test-Request").unwrap_or(""),
        )
        bodies.push(conn.read_all())
        conn.send_response(201, "Created", extra_headers={ "X-Test": "ok" })
        conn.text.write("accepted")
        conn.end_response()
      })
    }
    let transport : &@webpush.Transport = NativeHttpTransport::new()
    let request : @webpush.HttpRequest = {
      verb: "POST",
      url: "http://127.0.0.1:\{port}/push/abc",
      headers: Map([("X-Test-Request", "yes")]),
      body: Some(b"payload"),
    }
    let response = match transport.send(request) {
      Ok(response) => response
      Err(_) => fail("native transport request failed")
    }
    assert_eq(response.status, 201)
    assert_eq(response.headers.get("X-Test"), Some("ok"))
    assert_eq(response.body, b"accepted")
    assert_eq(methods[0], "POST")
    assert_eq(paths[0], "/push/abc")
    assert_eq(request_headers[0], "yes")
    assert_eq(bodies[0], b"payload")
  }
}
