///|
fn decode_or_fail(text : String) -> Bytes {
  match base64url_decode(text) {
    Ok(bytes) => bytes
    Err(_) => abort("invalid base64url test fixture")
  }
}

///|
test "RFC 8291 Appendix A vector" {
  let ua_public = decode_or_fail(
    "BCVxsr7N_eNgVRqvHtD0zTZsEc6-VV-JvLexhqUzORcxaOzi6-AYWXvTBHm4bjyPjs7Vd8pZGH6SRpkNtoIAiw4",
  )
  let auth = decode_or_fail("BTBZMqHH6r4Tts7J_aSIgg")
  let as_private = decode_or_fail("yfWPiYE-n46HLnH0KqZOF1fJJU3MYrct3AELtAQ-oRw")
  let salt = decode_or_fail("DGv6ra1nlYgDCS1FRnbzlw")
  let payload = utf8_bytes("When I grow up, I want to be a watermelon")
  let expected_body = decode_or_fail(
    "DGv6ra1nlYgDCS1FRnbzlwAAEABBBP4z9KsN6nGRTbVYI_c7VJSPQTBtkgcy27mlmlMoZIIgDll6e3vCYLocInmYWAmS6TlzAC8wEqKK6PBru3jl7A_yl95bQpu6cVPTpK4Mqgkf1CXztLVBSt2Ks3oZwbuwXPXLWyouBWLVWGNWQexSgSxsj_Qulcy4a-fN",
  )
  let body = match
    encrypt_payload_with(
      ua_public[:],
      auth[:],
      payload[:],
      as_private[:],
      salt[:],
    ) {
    Ok(body) => body
    Err(_) => fail("encryption failed")
  }
  assert_eq(body, expected_body)
}

///|
test "encrypted zero-byte plaintext differs from no body" {
  let ua_public = decode_or_fail(
    "BCVxsr7N_eNgVRqvHtD0zTZsEc6-VV-JvLexhqUzORcxaOzi6-AYWXvTBHm4bjyPjs7Vd8pZGH6SRpkNtoIAiw4",
  )
  let auth = decode_or_fail("BTBZMqHH6r4Tts7J_aSIgg")
  let body = match encrypt_aes128gcm(ua_public[:], auth[:], b""[:]) {
    Ok(body) => body
    Err(InvalidSubscription(message)) => fail(message)
    Err(InvalidRequest(message)) => fail(message)
    Err(InvalidVapid(message)) => fail(message)
    Err(CryptoError(message)) => fail(message)
    Err(TransportError(_)) => fail("unexpected transport error")
  }
  assert_eq(body.length(), 86 + 1 + 16)
}
