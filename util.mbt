///|
pub fn base64url_encode(bytes : BytesView) -> String {
  @base64.encode(bytes, padding=false, url_safe=true)
}

///|
pub fn base64url_decode(text : String) -> Result[Bytes, String] {
  try @base64.decode(text, url_safe=true) catch {
    _ => Err("invalid base64url")
  } noraise {
    bytes => Ok(bytes)
  }
}

///|
pub fn utf8_bytes(text : String) -> Bytes {
  @utf8.encode(text)
}

///|
fn endpoint_authority(endpoint : String) -> Result[String, WebPushError] {
  if !endpoint.has_prefix("https://") {
    return Err(InvalidSubscription("subscription endpoint must be https://"))
  }
  let rest = endpoint[8:]
  let mut end = rest.length()
  for delimiter in ["/", "?", "#"] {
    match rest.find(delimiter) {
      Some(index) => if index < end { end = index }
      None => ()
    }
  }
  let authority = rest[:end].to_owned()
  if authority.length() == 0 {
    return Err(InvalidSubscription("subscription endpoint has no host"))
  }
  if authority.contains("@") {
    return Err(
      InvalidSubscription("subscription endpoint must not include userinfo"),
    )
  }
  Ok(authority)
}

///|
pub fn endpoint_origin(endpoint : String) -> Result[String, WebPushError] {
  let authority = match endpoint_authority(endpoint) {
    Ok(authority) => authority
    Err(error) => return Err(error)
  }
  let authority = if authority.has_suffix(":443") {
    authority[:authority.length() - 4].to_owned()
  } else {
    authority
  }
  Ok("https://" + authority)
}

///|
pub fn endpoint_host(endpoint : String) -> Result[String, WebPushError] {
  let authority = match endpoint_authority(endpoint) {
    Ok(authority) => authority
    Err(error) => return Err(error)
  }
  if authority.has_prefix("[") {
    match authority.find("]") {
      Some(index) => Ok(authority[:index + 1].to_owned())
      None => Err(InvalidSubscription("invalid IPv6 endpoint host"))
    }
  } else {
    match authority.find(":") {
      Some(index) => Ok(authority[:index].to_owned())
      None => Ok(authority)
    }
  }
}

///|
/// A small helper used to keep the public response excerpt bounded.
pub fn excerpt(bytes : Bytes, limit~ : Int32 = 256) -> String {
  let end = if bytes.length() > limit { limit } else { bytes.length() }
  @utf8.decode_lossy(bytes[:end])
}

///|
pub fn hex_decode(text : String) -> Result[Bytes, String] {
  try @hex.decode(text) catch {
    _ => Err("invalid hex")
  } noraise {
    bytes => Ok(bytes)
  }
}
