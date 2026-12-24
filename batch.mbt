///|
/// One item in a batch. Each item carries its own tenant credentials and
/// delivery options, so a batch can mix tenants.
pub(all) struct BatchItem {
  subscription : PushSubscription
  vapid : VapidConfig
  payload : Bytes?
  options : SendOptions
}

///|
pub fn BatchItem::new(
  subscription : PushSubscription,
  vapid : VapidConfig,
) -> BatchItem {
  { subscription, vapid, payload: None, options: SendOptions::new(), }
}

///|
pub(all) struct BatchSendOptions {
  vapid_cache : VapidTokenCache?
  retry_policy : RetryPolicy?
  max_concurrency : Int32
}

///|
pub fn BatchSendOptions::new() -> BatchSendOptions {
  { vapid_cache: None, retry_policy: None, max_concurrency: 4, }
}

///|
pub(all) struct BatchItemResult {
  index : Int32
  result : Result[DeliveryResult, WebPushError]
}

///|
pub(all) struct BatchResult {
  results : Array[BatchItemResult]
}

///|
pub fn BatchResult::success_count(self : BatchResult) -> Int32 {
  let mut count = 0
  for item in self.results {
    match item.result {
      Ok(delivery) => if delivery.outcome == Success { count = count + 1 }
      Err(_) => ()
    }
  }
  count
}

///|
pub fn BatchResult::failure_count(self : BatchResult) -> Int32 {
  self.results.length() - self.success_count()
}

///|
pub fn BatchResult::retryable_count(self : BatchResult) -> Int32 {
  let mut count = 0
  for item in self.results {
    match item.result {
      Ok(delivery) => if delivery.retryable { count = count + 1 }
      Err(_) => ()
    }
  }
  count
}

///|
pub fn BatchResult::subscription_gone_count(self : BatchResult) -> Int32 {
  let mut count = 0
  for item in self.results {
    match item.result {
      Ok(delivery) =>
        if delivery.outcome == SubscriptionGone {
          count = count + 1
        }
      Err(_) => ()
    }
  }
  count
}

///|
fn batch_task(
  transport : &Transport,
  item : BatchItem,
  index : Int32,
  cache : VapidTokenCache?,
  policy : RetryPolicy?,
) -> async () -> BatchItemResult {
  async fn() -> BatchItemResult {
    let result = match cache {
      Some(cache) =>
        match policy {
          Some(policy) =>
            send_cached_with_retry(
              transport,
              cache,
              item.subscription,
              item.payload,
              item.vapid,
              item.options,
              policy,
            )
          None =>
            send_cached(
              transport,
              cache,
              item.subscription,
              item.payload,
              item.vapid,
              item.options,
            )
        }
      None =>
        match policy {
          Some(policy) =>
            send_with_retry(
              transport,
              item.subscription,
              item.payload,
              item.vapid,
              item.options,
              policy,
            )
          None =>
            send(
              transport,
              item.subscription,
              item.payload,
              item.vapid,
              item.options,
            )
        }
    }
    { index, result, }
  }
}

///|
/// Sends multiple Web Push messages with bounded concurrency. Per-item failures
/// are returned in `BatchResult` instead of failing the whole batch.
///
/// When a shared `VapidTokenCache` is supplied, cache access and signing happen
/// synchronously on the caller's event loop before each transport await.
pub async fn send_batch(
  transport : &Transport,
  items : Array[BatchItem],
  settings : BatchSendOptions,
) -> BatchResult {
  if items.length() == 0 {
    return { results: [], }
  }
  let max_concurrency = if settings.max_concurrency < 1 {
    1
  } else {
    settings.max_concurrency
  }
  let tasks : Array[async () -> BatchItemResult] = []
  for index, item in items {
    tasks.push(
      batch_task(
        transport,
        item,
        index,
        settings.vapid_cache,
        settings.retry_policy,
      ),
    )
  }
  { results: @async.all(tasks, max_concurrency~), }
}
