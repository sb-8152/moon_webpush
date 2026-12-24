///|
fn parse_http_int(text : StringView) -> Int32? {
  try {
    let value = @string.parse_int(text)
    Some(value)
  } catch {
    _ => None
  }
}

///|
fn is_leap_year(year : Int32) -> Bool {
  (year % 4 == 0 && year % 100 != 0) || year % 400 == 0
}

///|
fn days_in_http_month(year : Int32, month : Int32) -> Int32 {
  if month == 2 {
    if is_leap_year(year) {
      29
    } else {
      28
    }
  } else if month == 4 || month == 6 || month == 9 || month == 11 {
    30
  } else {
    31
  }
}

///|
fn http_month_number(month : String) -> Int32? {
  match month {
    "Jan" => Some(1)
    "Feb" => Some(2)
    "Mar" => Some(3)
    "Apr" => Some(4)
    "May" => Some(5)
    "Jun" => Some(6)
    "Jul" => Some(7)
    "Aug" => Some(8)
    "Sep" => Some(9)
    "Oct" => Some(10)
    "Nov" => Some(11)
    "Dec" => Some(12)
    _ => None
  }
}

///|
fn days_since_unix_epoch(year : Int32, month : Int32, day : Int32) -> Int64 {
  let mut days = 0L
  for y = 1970; y < year; y = y + 1 {
    days = days + (if is_leap_year(y) { 366L } else { 365L })
  }
  for m = 1; m < month; m = m + 1 {
    days = days + days_in_http_month(year, m).to_int64()
  }
  days + (day - 1).to_int64()
}

///|
fn split_http_tokens(text : StringView) -> Array[String] {
  let tokens : Array[String] = []
  for part in text.split(" ") {
    let token = part.trim()
    if token.length() > 0 {
      tokens.push(token.to_owned())
    }
  }
  tokens
}

///|
/// Parses the three HTTP-date forms required for Retry-After:
/// IMF-fixdate, RFC 850, and asctime. Returns Unix epoch seconds.
fn parse_http_date_seconds(text : String) -> Int64? {
  let trimmed = text.trim()
  let has_comma = trimmed.find(",") is Some(_)
  let tokens = if has_comma {
    match trimmed.split_once(",") {
      Some((_, rest)) => split_http_tokens(rest.trim())
      None => return None
    }
  } else {
    split_http_tokens(trimmed)
  }
  let mut day = 0
  let mut month = 0
  let mut year = 0
  let mut time = ""
  if has_comma {
    if tokens.length() == 5 {
      day = match parse_http_int(tokens[0]) {
        Some(value) => value
        None => return None
      }
      month = match http_month_number(tokens[1]) {
        Some(value) => value
        None => return None
      }
      year = match parse_http_int(tokens[2]) {
        Some(value) => value
        None => return None
      }
      time = tokens[3]
      if tokens[4] != "GMT" {
        return None
      }
    } else if tokens.length() == 3 {
      let date_parts : Array[String] = []
      for part in tokens[0].split("-") {
        date_parts.push(part.to_owned())
      }
      if date_parts.length() != 3 {
        return None
      }
      day = match parse_http_int(date_parts[0]) {
        Some(value) => value
        None => return None
      }
      month = match http_month_number(date_parts[1]) {
        Some(value) => value
        None => return None
      }
      let short_year = match parse_http_int(date_parts[2]) {
        Some(value) => value
        None => return None
      }
      year = if short_year >= 70 {
        short_year + 1900
      } else {
        short_year + 2000
      }
      time = tokens[1]
      if tokens[2] != "GMT" {
        return None
      }
    } else {
      return None
    }
  } else {
    if tokens.length() != 5 {
      return None
    }
    month = match http_month_number(tokens[1]) {
      Some(value) => value
      None => return None
    }
    day = match parse_http_int(tokens[2]) {
      Some(value) => value
      None => return None
    }
    time = tokens[3]
    year = match parse_http_int(tokens[4]) {
      Some(value) => value
      None => return None
    }
  }
  if year < 1970 || year > 9999 || month < 1 || month > 12 {
    return None
  }
  if day < 1 || day > days_in_http_month(year, month) {
    return None
  }
  let time_parts : Array[String] = []
  for part in time.split(":") {
    time_parts.push(part.to_owned())
  }
  if time_parts.length() != 3 {
    return None
  }
  let hour = match parse_http_int(time_parts[0]) {
    Some(value) => value
    None => return None
  }
  let minute = match parse_http_int(time_parts[1]) {
    Some(value) => value
    None => return None
  }
  let second = match parse_http_int(time_parts[2]) {
    Some(value) => value
    None => return None
  }
  if hour < 0 ||
    hour > 23 ||
    minute < 0 ||
    minute > 59 ||
    second < 0 ||
    second > 59 {
    return None
  }
  let days = days_since_unix_epoch(year, month, day)
  Some(
    days * 86400L +
    hour.to_int64() * 3600L +
    minute.to_int64() * 60L +
    second.to_int64(),
  )
}
