///|
/// Builds a single Web Push request and sends it through the supplied transport.
pub async fn send(
  transport : &Transport,
  subscription : PushSubscription,
  payload : Bytes?,
  vapid : VapidConfig,
  options : SendOptions,
) -> Result[DeliveryResult, WebPushError] {
  let request = match build_request(subscription, payload, vapid, options) {
    Ok(request) => request
    Err(error) => return Err(error)
  }
  let response = match transport.send(request) {
    Ok(response) => response
    Err(error) => return Err(TransportError(error))
  }
  Ok(classify_response(response))
}

///|
pub async fn send_cached(
  transport : &Transport,
  cache : VapidTokenCache,
  subscription : PushSubscription,
  payload : Bytes?,
  vapid : VapidConfig,
  options : SendOptions,
) -> Result[DeliveryResult, WebPushError] {
  let request = match
    build_request_cached(cache, subscription, payload, vapid, options) {
    Ok(request) => request
    Err(error) => return Err(error)
  }
  let response = match transport.send(request) {
    Ok(response) => response
    Err(error) => return Err(TransportError(error))
  }
  Ok(classify_response(response))
}
