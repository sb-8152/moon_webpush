///|
/// A legacy `aesgcm` push message. The caller supplies VAPID/TTL/other headers.
pub struct LegacyAesGcmRequest {
  body : Bytes
  headers : Map[String, String]
}

///|
fn legacy_sha256() -> &@spec.Hash {
  @sha2.Hasher::new()
}

///|
fn legacy_combine(parts : Array[BytesView]) -> Bytes {
  let result : Array[Byte] = []
  for part in parts {
    for byte in part {
      result.push(byte)
    }
  }
  Bytes::from_array(result)
}

///|
fn legacy_encrypt_with(
  ua_public : BytesView,
  auth : BytesView,
  payload : BytesView,
  as_private : BytesView,
  salt : BytesView,
) -> Result[LegacyAesGcmRequest, @webpush.WebPushError] {
  if ua_public.length() != 65 || ua_public[0] != b'\x04' {
    return Err(
      @webpush.InvalidSubscription(
        "p256dh must be a 65-byte uncompressed P-256 point",
      ),
    )
  }
  if auth.length() != 16 {
    return Err(@webpush.InvalidSubscription("auth secret must be 16 bytes"))
  }
  if as_private.length() != 32 {
    return Err(@webpush.CryptoError("ephemeral private key must be 32 bytes"))
  }
  if salt.length() != 16 {
    return Err(@webpush.CryptoError("salt must be 16 bytes"))
  }
  if payload.length() > 4077 {
    return Err(
      @webpush.InvalidRequest(
        "payload exceeds the legacy aesgcm single-record limit",
      ),
    )
  }
  let as_public = @ecdh.public(as_private[:], curve=@curve.Curve::P256) catch {
    _ => return Err(@webpush.CryptoError("invalid ephemeral P-256 private key"))
  }
  let ecdh_secret = @ecdh.shared(
    as_private[:],
    ua_public[:],
    curve=@curve.Curve::P256,
  ) catch {
    _ =>
      return Err(
        @webpush.CryptoError("ECDH with the subscription public key failed"),
      )
  }
  let prk_combine = @hkdf.extract(ecdh_secret[:], legacy_sha256, salt=auth[:])
  let auth_info = legacy_combine([
    @webpush.utf8_bytes("Content-Encoding: auth")[:],
    b"\x00"[:],
  ])
  let ikm = @hkdf.expand(prk_combine, info=auth_info[:], len=32)
  let context = legacy_combine([
    @webpush.utf8_bytes("P-256")[:],
    b"\x00"[:],
    b"\x00\x41"[:],
    ua_public,
    b"\x00\x41"[:],
    as_public[:],
  ])
  let prk = @hkdf.extract(ikm[:], legacy_sha256, salt=salt[:])
  let cek_info = legacy_combine([
    @webpush.utf8_bytes("Content-Encoding: aesgcm")[:],
    b"\x00"[:],
    context[:],
  ])
  let cek = @hkdf.expand(prk, info=cek_info[:], len=16)
  let nonce_info = legacy_combine([
    @webpush.utf8_bytes("Content-Encoding: nonce")[:],
    b"\x00"[:],
    context[:],
  ])
  let nonce = @hkdf.expand(prk, info=nonce_info[:], len=12)
  let padded_plaintext = legacy_combine([b"\x00\x00"[:], payload])
  let cipher = @aes.Cipher::new(cek[:]) catch {
    _ => return Err(@webpush.CryptoError("AES-128 key setup failed"))
  }
  let gcm = @gcm.Gcm::new(cipher) catch {
    _ => return Err(@webpush.CryptoError("AES-128-GCM setup failed"))
  }
  let ciphertext = gcm.seal(nonce=nonce[:], plain=padded_plaintext[:])
  let salt_b64 = @webpush.base64url_encode(salt)
  let dh_b64 = @webpush.base64url_encode(as_public[:])
  let headers : Map[String, String] = Map([])
  headers.set("Content-Encoding", "aesgcm")
  headers.set("Content-Type", "application/octet-stream")
  headers.set("Encryption", "salt=\"" + salt_b64 + "\"")
  headers.set("Crypto-Key", "dh=\"" + dh_b64 + "\"")
  Ok({ body: ciphertext, headers, })
}

///|
/// Encrypts a push message using the legacy `aesgcm` content coding from
/// draft-ietf-webpush-encryption-04.
pub fn encrypt_legacy_aesgcm(
  ua_public : BytesView,
  auth : BytesView,
  payload : BytesView,
) -> Result[LegacyAesGcmRequest, @webpush.WebPushError] {
  let salt = @moonseed.bytes(16, @rng.source) catch {
    _ => return Err(@webpush.CryptoError("system random source is unavailable"))
  }
  let as_private = @ecdh.generate(@rng.source, curve=@curve.Curve::P256) catch {
    _ => return Err(@webpush.CryptoError("system random source is unavailable"))
  }
  legacy_encrypt_with(ua_public, auth, payload, as_private[:], salt[:])
}
