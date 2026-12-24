///|
struct CachedVapidAuthorization {
  authorization : String
  expiration : UInt64
}

///|
/// An in-memory, caller-owned VAPID token cache.
///
/// Entries are keyed by endpoint origin, a fingerprint of the VAPID private
/// key, and the VAPID subject. The cache never shares a token across tenants
/// that use different keys or different subjects.
pub struct VapidTokenCache {
  entries : Map[String, CachedVapidAuthorization]
}

///|
pub fn VapidTokenCache::new() -> VapidTokenCache {
  { entries: Map([]), }
}

///|
pub fn VapidTokenCache::clear(self : VapidTokenCache) -> Unit {
  self.entries.clear()
}

///|
pub fn VapidTokenCache::len(self : VapidTokenCache) -> Int32 {
  self.entries.length()
}

///|
pub fn VapidTokenCache::invalidate(
  self : VapidTokenCache,
  config : VapidConfig,
  endpoint : String,
) -> Result[Unit, WebPushError] {
  let key = match vapid_cache_key(config, endpoint) {
    Ok(key) => key
    Err(error) => return Err(error)
  }
  self.entries.remove(key)
  Ok(())
}

///|
pub fn VapidTokenCache::prune_expired(
  self : VapidTokenCache,
  now_ms : UInt64,
) -> Int32 {
  let now_seconds = now_ms / 1000UL
  let expired : Array[String] = []
  for key, entry in self.entries {
    if entry.expiration <= now_seconds {
      expired.push(key)
    }
  }
  let mut removed = 0
  for key in expired {
    self.entries.remove(key)
    removed = removed + 1
  }
  removed
}

///|
fn vapid_cache_key(
  config : VapidConfig,
  endpoint : String,
) -> Result[String, WebPushError] {
  let origin = match endpoint_origin(endpoint) {
    Ok(origin) => origin
    Err(error) => return Err(error)
  }
  match validate_vapid_config(config) {
    Ok(_) => ()
    Err(error) => return Err(error)
  }
  let fingerprint = @hex.encode(@sha2.hash(config.private_key[:]))
  Ok(origin + "\u{0}" + fingerprint + "\u{0}" + config.subject)
}

///|
pub fn VapidTokenCache::authorization(
  self : VapidTokenCache,
  config : VapidConfig,
  endpoint : String,
  now_ms : UInt64,
) -> Result[String, WebPushError] {
  let key = match vapid_cache_key(config, endpoint) {
    Ok(key) => key
    Err(error) => return Err(error)
  }
  let now_seconds = now_ms / 1000UL
  match self.entries.get(key) {
    Some(entry) =>
      if now_seconds + 60UL < entry.expiration {
        return Ok(entry.authorization)
      }
    None => ()
  }
  let signed = match sign_vapid(config, endpoint, now_ms) {
    Ok(signed) => signed
    Err(error) => return Err(error)
  }
  self.entries.set(key, {
    authorization: signed.authorization,
    expiration: signed.expiration,
  })
  Ok(signed.authorization)
}

///|
pub fn VapidTokenCache::authorization_now(
  self : VapidTokenCache,
  config : VapidConfig,
  endpoint : String,
) -> Result[String, WebPushError] {
  self.authorization(config, endpoint, @env.now())
}
