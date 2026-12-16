///|
pub fn build_vapid_authorization(
  config : VapidConfig,
  endpoint : String,
) -> Result[String, WebPushError] {
  build_vapid_authorization_at(config, endpoint, @env.now())
}

///|
pub fn build_vapid_authorization_at(
  config : VapidConfig,
  endpoint : String,
  now_ms : UInt64,
) -> Result[String, WebPushError] {
  let origin = match endpoint_origin(endpoint) {
    Ok(origin) => origin
    Err(error) => return Err(error)
  }
  if !config.subject.has_prefix("mailto:") &&
    !config.subject.has_prefix("https:") {
    return Err(InvalidVapid("VAPID subject must start with mailto: or https:"))
  }
  if config.private_key.length() != 32 {
    return Err(InvalidVapid("VAPID private key must be 32 bytes"))
  }
  let signer = @ecdsa.PrivateKey::new(
    config.private_key[:],
    curve=@curve.Curve::P256,
  ) catch {
    _ => return Err(InvalidVapid("invalid P-256 VAPID private key"))
  }
  let public_key = signer.public().bytes()
  if public_key.length() != 65 || public_key[0] != b'\x04' {
    return Err(
      InvalidVapid("failed to derive an uncompressed P-256 public key"),
    )
  }
  let expiration = now_ms / 1000UL + 3600UL
  let header = "{\"alg\":\"ES256\",\"typ\":\"JWT\"}"
  let aud_json = @json.Json::string(origin).stringify()
  let sub_json = @json.Json::string(config.subject).stringify()
  let payload = "{\"aud\":" +
    aud_json +
    ",\"exp\":" +
    expiration.to_string() +
    ",\"sub\":" +
    sub_json +
    "}"
  let header_b64 = base64url_encode(utf8_bytes(header))
  let payload_b64 = base64url_encode(utf8_bytes(payload))
  let signing_input = header_b64 + "." + payload_b64
  let signature = signer.sign(utf8_bytes(signing_input))
  if signature.length() != 64 {
    return Err(CryptoError("unexpected VAPID signature length"))
  }
  let token = signing_input + "." + base64url_encode(signature)
  let public_b64 = base64url_encode(public_key)
  Ok("vapid t=" + token + ", k=" + public_b64)
}
