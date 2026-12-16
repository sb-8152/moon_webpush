///|
fn legacy_test_decode(text : String) -> Bytes {
  match @webpush.base64url_decode(text) {
    Ok(bytes) => bytes
    Err(_) => abort("invalid base64url fixture")
  }
}

///|
test "legacy aesgcm draft-04 test vector" {
  let ua_public = legacy_test_decode(
    "BCEkBjzL8Z3C-oi2Q7oE5t2Np-p7osjGLg93qUP0wvqRT21EEWyf0cQDQcakQMqz4hQKYOQ3il2nNZct4HgAUQU",
  )
  let auth = legacy_test_decode("R29vIGdvbyBnJyBqb29iIQ")
  let as_private = legacy_test_decode(
    "nCScek-QpEjmOOlT-rQ38nZzvdPlqa00Zy0i6m2OJvY",
  )
  let salt = legacy_test_decode("lngarbyKfMoi9Z75xYXmkg")
  let payload = @webpush.utf8_bytes("I am the walrus")
  let expected = legacy_test_decode(
    "6nqAQUME8hNqw5J3kl8cpVVJylXKYqZOeseZG8UueKpA",
  )
  let result = match
    legacy_encrypt_with(
      ua_public[:],
      auth[:],
      payload[:],
      as_private[:],
      salt[:],
    ) {
    Ok(result) => result
    Err(_) => fail("legacy encryption failed")
  }
  assert_eq(result.body, expected)
  assert_eq(result.headers.get("Content-Encoding"), Some("aesgcm"))
  assert_eq(
    result.headers.get("Encryption"),
    Some("salt=\"lngarbyKfMoi9Z75xYXmkg\""),
  )
  assert_eq(
    result.headers.get("Crypto-Key"),
    Some(
      "dh=\"BNoRDbb84JGm8g5Z5CFxurSqsXWJ11ItfXEWYVLE85Y7CYkDjXsIEc4aqxYaQ1G8BqkXCJ6DPpDrWtdWj_mugHU\"",
    ),
  )
}

///|
test "legacy aesgcm rejects an invalid public key" {
  let result = encrypt_legacy_aesgcm(
    b"\x04"[:],
    b"0123456789abcdef"[:],
    b"hello"[:],
  )
  assert_true(result is Err(_))
}
