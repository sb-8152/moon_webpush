///|
pub fn parse_subscription(
  text : String,
) -> Result[PushSubscription, WebPushError] {
  let value = @json.parse(text) catch {
    _ => return Err(InvalidSubscription("invalid subscription JSON"))
  }
  parse_subscription_json(value)
}

///|
pub fn parse_subscription_json(
  value : @json.Json,
) -> Result[PushSubscription, WebPushError] {
  let obj = match value {
    @json.Json::Object(obj) => obj
    _ => return Err(InvalidSubscription("subscription must be a JSON object"))
  }
  let endpoint = match obj.get("endpoint") {
    Some(@json.Json::String(endpoint)) => endpoint
    _ => return Err(InvalidSubscription("subscription endpoint is missing"))
  }
  let _ = match endpoint_origin(endpoint) {
    Ok(origin) => origin
    Err(_) => return Err(InvalidSubscription("invalid subscription endpoint"))
  }
  let expiration_time = match obj.get("expirationTime") {
    None | Some(@json.Json::Null) => None
    Some(@json.Json::Number(ms, ..)) => Some(ms.to_int64())
    _ =>
      return Err(InvalidSubscription("expirationTime must be a number or null"))
  }
  let keys = match obj.get("keys") {
    Some(@json.Json::Object(keys)) => keys
    _ => return Err(InvalidSubscription("subscription keys are missing"))
  }
  let p256dh_text = match keys.get("p256dh") {
    Some(@json.Json::String(value)) => value
    _ => return Err(InvalidSubscription("subscription keys.p256dh is missing"))
  }
  let auth_text = match keys.get("auth") {
    Some(@json.Json::String(value)) => value
    _ => return Err(InvalidSubscription("subscription keys.auth is missing"))
  }
  let p256dh = match base64url_decode(p256dh_text) {
    Ok(bytes) => bytes
    Err(_) =>
      return Err(InvalidSubscription("keys.p256dh is not valid base64url"))
  }
  let auth = match base64url_decode(auth_text) {
    Ok(bytes) => bytes
    Err(_) =>
      return Err(InvalidSubscription("keys.auth is not valid base64url"))
  }
  if p256dh.length() != 65 || p256dh[0] != b'\x04' {
    return Err(
      InvalidSubscription(
        "keys.p256dh must be an uncompressed P-256 public key",
      ),
    )
  }
  let valid_point = try {
    let _ = @ecdsa.PublicKey::new(p256dh[:], curve=@curve.Curve::P256)
    true
  } catch {
    _ => false
  }
  if !valid_point {
    return Err(InvalidSubscription("keys.p256dh is not a P-256 point"))
  }
  if auth.length() != 16 {
    return Err(InvalidSubscription("keys.auth must be 16 bytes"))
  }
  Ok({ endpoint, expiration_time, p256dh, auth, })
}
