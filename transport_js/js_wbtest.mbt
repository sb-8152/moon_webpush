///|
test "map HTTP verbs to Fetch request methods" {
  assert_eq(js_request_method("GET"), @http.RequestMethod::Get)
  assert_eq(js_request_method("POST"), @http.RequestMethod::Post)
  assert_eq(js_request_method("PUT"), @http.RequestMethod::Put)
  assert_eq(js_request_method("DELETE"), @http.RequestMethod::Delete)
  assert_eq(js_request_method("PATCH"), @http.RequestMethod::Patch)
  match js_request_method("CUSTOM") {
    @http.RequestMethod::Extension(name) => assert_eq(name, "CUSTOM")
    _ => fail("custom verb must be preserved")
  }
}
