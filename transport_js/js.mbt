///|
/// A Fetch-based transport for server-side JavaScript runtimes such as
/// Node.js and edge workers. Browser pages use PushManager instead of this
/// server-side sender.
pub struct JsFetchTransport {}

///|
pub fn JsFetchTransport::new() -> JsFetchTransport {
  JsFetchTransport::{ }
}

///|
fn js_request_method(verb : String) -> @http.RequestMethod {
  match verb {
    "GET" => @http.RequestMethod::Get
    "HEAD" => @http.RequestMethod::Head
    "POST" => @http.RequestMethod::Post
    "PUT" => @http.RequestMethod::Put
    "DELETE" => @http.RequestMethod::Delete
    "PATCH" => @http.RequestMethod::Patch
    other => @http.RequestMethod::Extension(other)
  }
}

///|
pub impl @webpush.Transport for JsFetchTransport with fn send(_self, request) {
  let headers : Map[@http.CaseInsensitiveString, String] = Map([])
  for (key, value) in request.headers {
    headers.set(@http.CaseInsensitiveString(key), value)
  }
  let body = match request.body {
    Some(body) => body
    None => b""
  }
  let result = @http.request_binary(
    js_request_method(request.verb),
    request.url,
    body[:],
    headers~,
  ) catch {
    _ => return Err(@webpush.TransportError::new("HTTP request failed"))
  }
  let (response_header, response_body) = result
  let response_headers : Map[String, String] = Map([])
  for (key, value) in response_header.headers {
    response_headers.set(key.to_string(), value)
  }
  Ok({
    status: response_header.code,
    headers: response_headers,
    body: response_body.binary(),
  })
}
