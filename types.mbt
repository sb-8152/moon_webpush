///|
#derive(Eq, @debug.Debug)
pub(all) enum Urgency {
  VeryLow
  Low
  Normal
  High
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct SendOptions {
  ttl : Int32
  urgency : Urgency
  topic : String?
  allowed_hosts : Array[String]?
}

///|
pub fn SendOptions::new() -> SendOptions {
  { ttl: 86400, urgency: Normal, topic: None, allowed_hosts: None, }
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct VapidConfig {
  private_key : Bytes
  subject : String
}

///|
pub fn VapidConfig::new(private_key : Bytes, subject : String) -> VapidConfig {
  { private_key, subject, }
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct PushSubscription {
  endpoint : String
  expiration_time : Int64?
  p256dh : Bytes
  auth : Bytes
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct HttpRequest {
  verb : String
  url : String
  headers : Map[String, String]
  body : Bytes?
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct HttpResponse {
  status : Int32
  headers : Map[String, String]
  body : Bytes
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct TransportError {
  message : String
}

///|
pub fn TransportError::new(message : String) -> TransportError {
  { message, }
}

///|
#derive(Eq, @debug.Debug)
pub(all) enum WebPushError {
  InvalidSubscription(String)
  InvalidRequest(String)
  InvalidVapid(String)
  CryptoError(String)
  TransportError(TransportError)
}

///|
#derive(Eq, @debug.Debug)
pub(all) enum ResponseOutcome {
  Success
  InvalidRequest
  VapidRejected
  SubscriptionNotFound
  Timeout
  SubscriptionGone
  PayloadTooLarge
  RateLimited
  ServerError
  Unexpected
}

///|
#derive(Eq, @debug.Debug)
pub(all) enum SubscriptionState {
  Active
  Invalid
  Unknown
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct RetryHint {
  raw : String
  seconds : Int32?
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct DeliveryResult {
  status : Int32
  outcome : ResponseOutcome
  retryable : Bool
  retry_after : RetryHint?
  subscription_state : SubscriptionState
  body_excerpt : String?
}

///|
pub(open) trait Transport {
  async fn send(Self, HttpRequest) -> Result[HttpResponse, TransportError]
}

///|
/// A deterministic in-memory transport for tests.
pub(all) struct MockTransport {
  responses : Array[Result[HttpResponse, TransportError]]
  requests : Array[HttpRequest]
}

///|
pub fn MockTransport::new(
  responses : Array[Result[HttpResponse, TransportError]],
) -> MockTransport {
  { responses, requests: [], }
}

///|
pub impl Transport for MockTransport with fn send(self, request) {
  self.requests.push(request)
  if self.responses.length() == 0 {
    Err(TransportError::new("mock transport has no scripted response"))
  } else {
    self.responses.remove(0)
  }
}
