///|
/// A transport whose network operation is supplied by the embedding host.
///
/// This is the injection point for wasm-gc hosts and other runtimes that do
/// not expose a standard network client to the library.
pub struct CallbackTransport {
  handler : async (@webpush.HttpRequest) -> Result[
    @webpush.HttpResponse,
    @webpush.TransportError,
  ]
}

///|
pub fn CallbackTransport::new(
  handler : async (@webpush.HttpRequest) -> Result[
    @webpush.HttpResponse,
    @webpush.TransportError,
  ],
) -> CallbackTransport {
  { handler, }
}

///|
pub impl @webpush.Transport for CallbackTransport with fn send(self, request) {
  (self.handler)(request)
}
