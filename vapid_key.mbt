///|
/// A generated VAPID P-256 key pair. The private key is kept as raw bytes;
/// callers should store it in their own secret manager.
pub struct VapidKeyPair {
  private_key : Bytes
  public_key : Bytes
}

///|
pub fn VapidKeyPair::generate() -> Result[VapidKeyPair, WebPushError] {
  let key = @ecdsa.PrivateKey::generate(@rng.source, curve=@curve.Curve::P256) catch {
    _ => return Err(CryptoError("system random source is unavailable"))
  }
  let private_key = key.bytes()
  let public_key = key.public().bytes()
  if public_key.length() != 65 || public_key[0] != b'\x04' {
    return Err(CryptoError("failed to derive a VAPID public key"))
  }
  Ok({ private_key, public_key, })
}

///|
pub fn VapidKeyPair::config(
  self : VapidKeyPair,
  subject : String,
) -> VapidConfig {
  VapidConfig::new(self.private_key, subject)
}

///|
pub fn VapidKeyPair::public_key_b64url(self : VapidKeyPair) -> String {
  base64url_encode(self.public_key[:])
}
