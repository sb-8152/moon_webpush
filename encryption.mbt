///|
pub const MAX_PLAINTEXT : Int32 = 3993

///|
const AES128GCM_HEADER_SIZE : Int32 = 86

///|
const AEAD_TAG_SIZE : Int32 = 16

///|
const PADDING_DELIMITER_SIZE : Int32 = 1

///|
fn sha256() -> &@spec.Hash {
  @sha2.Hasher::new()
}

///|
fn combine(parts : Array[BytesView]) -> Bytes {
  let result : Array[Byte] = []
  for part in parts {
    for byte in part {
      result.push(byte)
    }
  }
  Bytes::from_array(result)
}

///|
fn record_size_bytes() -> Bytes {
  // RFC 8188 encodes the record size in network byte order.
  // 4096 = 0x00001000.
  b"\x00\x00\x10\x00"
}

///|
fn key_info(ua_public : BytesView, as_public : BytesView) -> Bytes {
  combine([
    @utf8.encode("WebPush: info"[:]),
    b"\x00"[:],
    ua_public,
    as_public,
  ])
}

///|
fn encrypt_payload_with(
  ua_public : BytesView,
  auth : BytesView,
  payload : BytesView,
  ephemeral_private : BytesView,
  salt : BytesView,
) -> Result[Bytes, WebPushError] {
  if ua_public.length() != 65 || ua_public[0] != b'\x04' {
    return Err(InvalidSubscription("p256dh must be a 65-byte uncompressed P-256 point"))
  }
  if auth.length() != 16 {
    return Err(InvalidSubscription("auth secret must be 16 bytes"))
  }
  if ephemeral_private.length() != 32 {
    return Err(CryptoError("ephemeral private key must be 32 bytes"))
  }
  if salt.length() != 16 {
    return Err(CryptoError("salt must be 16 bytes"))
  }
  if payload.length() > MAX_PLAINTEXT {
    return Err(InvalidRequest("payload exceeds the Web Push single-record limit"))
  }
  let as_public = try @ecdh.public(
    ephemeral_private[:],
    curve=@curve.Curve::P256,
  ) catch {
    _ => return Err(CryptoError("invalid ephemeral P-256 private key"))
  }
  let ecdh_secret = try @ecdh.shared(
    ephemeral_private[:],
    ua_public[:],
    curve=@curve.Curve::P256,
  ) catch {
    _ => return Err(CryptoError("ECDH with the subscription public key failed"))
  }
  let prk_key = @hkdf.extract(ecdh_secret[:], sha256, salt=auth[:])
  let info = key_info(ua_public, as_public[:])
  let ikm = @hkdf.expand(prk_key, info=info[:], len=32)
  let prk = @hkdf.extract(ikm[:], sha256, salt=salt[:])
  let cek_info = combine([
    @utf8.encode("Content-Encoding: aes128gcm"[:]),
    b"\x00"[:],
  ])
  let cek = @hkdf.expand(prk, info=cek_info[:], len=16)
  let nonce_info = combine([
    @utf8.encode("Content-Encoding: nonce"[:]),
    b"\x00"[:],
  ])
  let nonce = @hkdf.expand(prk, info=nonce_info[:], len=12)
  let plaintext = combine([payload, b"\x02"[:]])
  let cipher = try @aes.Cipher::new(cek[:]) catch {
    _ => return Err(CryptoError("AES-128 key setup failed"))
  }
  let gcm = try @gcm.Gcm::new(cipher) catch {
    _ => return Err(CryptoError("AES-128-GCM setup failed"))
  }
  let encrypted = gcm.seal(nonce=nonce[:], plain=plaintext[:])
  let header = combine([
    salt[:],
    record_size_bytes()[:],
    b"\x41"[:],
    as_public[:],
  ])
  Ok(combine([header[:], encrypted[:]]))
}

///|
/// Encrypts a payload for a subscription using RFC 8291 aes128gcm.
pub fn encrypt_aes128gcm(
  ua_public : BytesView,
  auth : BytesView,
  payload : BytesView,
) -> Result[Bytes, WebPushError] {
  let salt = try @moonseed.bytes(16, @rng.source) catch {
    _ => return Err(CryptoError("system random source is unavailable"))
  }
  let ephemeral_private = try @ecdh.generate(
    @rng.source,
    curve=@curve.Curve::P256,
  ) catch {
    _ => return Err(CryptoError("system random source is unavailable"))
  }
  encrypt_payload_with(
    ua_public,
    auth,
    payload,
    ephemeral_private[:],
    salt[:],
  )
}

///|
pub fn encrypted_record_overhead() -> Int32 {
  AES128GCM_HEADER_SIZE + AEAD_TAG_SIZE + PADDING_DELIMITER_SIZE
}
