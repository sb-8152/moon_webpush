# moon_webpush

[![CI](https://github.com/sb-8152/moon_webpush/actions/workflows/ci.yml/badge.svg)](https://github.com/sb-8152/moon_webpush/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

项目文档：[CHANGELOG](CHANGELOG.md) · [技术方案版本路线](TECHNICAL_PLAN_VERSIONS.md) · [MVP 技术设计](MVP_TECHNICAL_DESIGN.md)

## 项目简介

moon_webpush 是 MoonBit 的 Web Push 发送库，当前 v1.1 实现服务端发送闭环：

- PushSubscription JSON 解析、序列化与过期检查；
- VAPID P-256 密钥、ES256 JWT 与 `Authorization` 头；
- RFC 8291 / RFC 8188 `aes128gcm` 载荷加密；
- 请求头构造（Authorization、TTL、Urgency、Topic、Content-Encoding）；
- Push Service 响应分类、Retry-After 和订阅失效标记；
- `Transport` 抽象、内存 Mock 和 native HTTP 适配器；
- 多租户 VAPID token 缓存（按 origin、密钥标识、subject 隔离）；
- 可选重试策略（408/429/5xx，受 TTL 和 Retry-After 约束）；
- HTTP-date 形式的 Retry-After 与指数退避抖动；
- 批量发送 API（并发限制、逐项结果、租户隔离）；
- VAPID 缓存失效与过期清理；
- endpoint 主机白名单校验；
- 服务端 JS Fetch 适配器；
- wasm-gc / 宿主注入的 `CallbackTransport`；
- 超时包装器 `TimeoutTransport`；
- VAPID 密钥对生成与轮换辅助；
- 可选 legacy `aesgcm` 兼容模块（独立 package）；
- CLI 结果退出码、基准测试；
- 可运行示例和自动化测试。

库内不保存订阅、私钥或重试队列；网络 I/O 通过 `Transport` 注入。VAPID token 缓存使用调用方创建的 `VapidTokenCache`。

## 环境要求

- MoonBit 工具链：`0.1.20261207` 或更新版本；
- 测试当前可在 `wasm` 目标运行；
- 使用 native 测试或 native HTTP 适配器时，需要本机有 C 编译器（`cc`/`gcc`/`clang`）。

## 安装

从 mooncakes.io 安装：

```bash
moon add sb-8152/moon_webpush
```

> MoonBit 1.0 之前 mooncakes.io 只允许 0.x 版本；本仓库的 v1.1.0 功能里程碑在 mooncakes.io 上首次发布为 `0.11.0`，当前最新版本为 `0.11.1`。

从源码使用：

```bash
git clone https://github.com/sb-8152/moon_webpush.git
cd moon_webpush
moon version --all
```

## 最小示例

仓库自带一个可重复运行的 Mock 示例：

```bash
moon run --target wasm examples/mock_send
```

预期输出：

```text
status=201
retryable=false
subscription=active
```

示例源码在 `examples/mock_send/main.mbt`。它解析一个浏览器 PushSubscription、构造 VAPID 配置、加密 payload，并通过 `MockTransport` 返回 201。批量发送示例：

```bash
moon run --target wasm examples/batch_send
```

真实发送时将 `MockTransport` 换成 `NativeHttpTransport`：

```moonbit
let native = @transport_native.NativeHttpTransport::new()
let result = @webpush.send(
  native,
  subscription,
  payload,
  @webpush.VapidConfig::new(private_key, "mailto:you@example.com"),
  @webpush.SendOptions::new(),
)
```

## CLI 使用

CLI 通过环境变量接收输入：

| 环境变量 | 说明 |
|---|---|
| `WEBPUSH_SUBSCRIPTION` | PushSubscription JSON |
| `WEBPUSH_VAPID_PRIVATE_KEY` | VAPID P-256 私钥，32 字节，base64url |
| `WEBPUSH_VAPID_SUBJECT` | `mailto:...` 或 `https://...` |
| `WEBPUSH_PAYLOAD` | 可选，待发送文本 |
| `WEBPUSH_MOCK` | 设为 `1` 时使用 MockTransport |
| `WEBPUSH_DRY_RUN` | 设为 `1` 时只输出请求 JSON，不发送 |

PowerShell 示例：

```powershell
$env:WEBPUSH_SUBSCRIPTION = Get-Content examples/subscription.json -Raw
$env:WEBPUSH_VAPID_PRIVATE_KEY = "yfWPiYE-n46HLnH0KqZOF1fJJU3MYrct3AELtAQ-oRw"
$env:WEBPUSH_VAPID_SUBJECT = "mailto:test@example.com"
$env:WEBPUSH_PAYLOAD = "hello from moon_webpush"
$env:WEBPUSH_MOCK = "1"
moon run --target wasm cmd/main
```

去掉 `WEBPUSH_MOCK` 后会使用 native HTTP 适配器发送到真实订阅 endpoint。`examples/subscription.json` 是测试用占位订阅，不能用于真实投递。

请求调试（不发送）：

```powershell
$env:WEBPUSH_DRY_RUN = "1"
moon run --target wasm cmd/main
```

输出为一个 JSON 对象，包含 `method`、`url`、`headers` 和 `body`；`body` 是 base64url 编码的密文，无 payload 时为 `null`。

CLI 退出码：

| 退出码 | 含义 |
|---|---|
| `0` | 投递成功 |
| `1` | 配置、解析或传输错误 |
| `2` | 订阅已失效（HTTP 410） |
| `3` | 可重试结果，如超时、429、5xx |
| `4` | 其他非成功投递结果 |

## 库 API 概览

- `parse_subscription(text)` / `serialize_subscription(subscription)`：解析、校验和序列化 PushSubscription JSON；
- `PushSubscription::is_expired_at(now_ms)`：检查订阅是否过期；
- `VapidConfig::new(private_key, subject)`：构造 VAPID 配置；
- `SendOptions::new()`：默认 TTL、Urgency、Topic 和 `allowed_hosts`；
- `build_request(...)`：构造 HTTP 请求，可单独测试；
- `build_request_cached(...)`：使用 VAPID token 缓存构造请求；
- `send(transport, subscription, payload, vapid, options)`：异步发送入口；
- `send_cached(...)`：带 VAPID token 缓存的异步发送；
- `send_with_retry(..., RetryPolicy::new())`：可选重试发送；
- `send_cached_with_retry(...)`：同时使用缓存与重试；
- `send_batch(transport, items, BatchSendOptions)`：批量发送，返回逐项结果和汇总；
- `BatchItem` / `BatchSendOptions` / `BatchResult`：批量发送的数据结构和统计；
- `VapidTokenCache`：按 origin、密钥指纹、subject 隔离的内存 token 缓存，支持 `invalidate` 和 `prune_expired`；
- `RetryPolicy`：最大尝试次数、退避延迟、抖动和 Retry-After 策略；
- `classify_response(response)`：HTTP 响应分类；
- `MockTransport`：确定性测试传输；
- `transport_native::NativeHttpTransport`：native HTTP 适配器；
- `transport_js::JsFetchTransport`：服务端 JavaScript/边缘运行时的 Fetch 适配器；
- `transport_host::CallbackTransport`：由宿主注入网络回调；
- `TimeoutTransport`：为另一个 Transport 增加超时取消；
- `VapidKeyPair`：生成 VAPID P-256 密钥对并提供配置；
- `legacy_aesgcm::encrypt_legacy_aesgcm`：可选 legacy `aesgcm` 消息加密。

## 测试与 CI

运行测试：

```bash
moon test --target wasm
```

当前测试覆盖：

- PushSubscription 合法/非法输入、序列化往返和过期检查；
- VAPID JWT 生成、签名校验和 claims；
- RFC 8291 Appendix A 官方测试向量；
- 加密空载荷与零字节明文的差异；
- 请求头和发送选项校验；
- 响应状态码、Retry-After 和订阅失效标记；
- MockTransport 的异步发送闭环；
- VAPID token 缓存的跨路径复用、租户隔离、subject 隔离、过期刷新、失效和清理；
- 可选重试：临时错误重试、最大尝试次数、TTL 限制、Retry-After（秒数和 HTTP-date）和抖动；
- 批量发送：逐项结果、汇总计数、租户隔离和并发上限；
- endpoint 主机白名单；
- JS Fetch 方法映射、宿主回调 Transport、超时 Transport；
- 本地 HTTP server 上的 native transport 集成；
- VAPID 密钥对生成与签名配置；
- legacy `aesgcm` draft-04 测试向量。

CI 位于 `.github/workflows/ci.yml`，使用 `--deny-warn` 检查，并覆盖 wasm、native、JS 测试、wasm release 测试和 benchmark。

## v0.2 可选能力

### 多租户 VAPID token 缓存

缓存键包含 endpoint origin、VAPID 私钥指纹和 subject。不同租户、不同密钥或不同 subject 不会共享 token。

```moonbit
let cache = @webpush.VapidTokenCache::new()
let result = @webpush.send_cached(
  transport,
  cache,
  subscription,
  payload,
  vapid,
  options,
)
```

### 可选重试

基础 `send` 不会自动重试。需要重试时显式使用 `send_with_retry`：

```moonbit
let policy = @webpush.RetryPolicy::new()
let result = @webpush.send_with_retry(
  transport,
  subscription,
  payload,
  vapid,
  options,
  policy,
)
```

重试只针对 408、429 和 5xx；等待时间受 `TTL` 约束，并优先尊重 `Retry-After`（支持秒数和 HTTP-date）。库不提供持久化重试队列或定时调度。

### endpoint 主机白名单

```moonbit
let options = {
  ttl: 3600,
  urgency: Normal,
  topic: None,
  allowed_hosts: Some(["push.example.net"]),
}
```

## v0.3 多运行时

### JS Fetch 适配器

`transport_js::JsFetchTransport` 使用宿主提供的 Fetch 实现 `Transport`。它面向 Node.js、边缘 JS 等**服务端**运行时，不是浏览器页面发送 Web Push 的入口。

```moonbit
let transport = @transport_js.JsFetchTransport::new()
let result = @webpush.send(
  transport,
  subscription,
  payload,
  vapid,
  options,
)
```

### wasm-gc 宿主 Transport

`transport_host::CallbackTransport` 不内置网络栈。宿主把 `async (HttpRequest) -> Result[HttpResponse, TransportError]` 回调注入即可：

```moonbit
let transport = @transport_host.CallbackTransport::new(
  async fn(request) -> Result[HttpResponse, TransportError] {
    // 由宿主调用其网络能力并返回 HttpResponse
    Ok({ status: 201, headers: Map([]), body: b"" })
  },
)
```

### 超时

`TimeoutTransport` 包装任意 `Transport`，超时后返回传输错误；调用方取消外层 async 任务时，底层异步 I/O 也可随之取消。

```moonbit
let transport = TimeoutTransport::new(native, 5000)
```

## v1.0 稳定版

### VAPID 密钥对生成与轮换

```moonbit
let pair = @webpush.VapidKeyPair::generate()
let config = pair.config("mailto:you@example.com")
let public_key = pair.public_key_b64url()
```

更换密钥时生成新的 `VapidKeyPair` 并使用新的 `VapidConfig` 即可；如果使用了 `VapidTokenCache`，不同私钥指纹会自然产生不同缓存键。

### legacy aesgcm 兼容模块

`legacy_aesgcm` 是独立 package，不进入核心发送路径。它实现 draft-ietf-webpush-encryption-04 的 `aesgcm` 单记录加密，返回密文以及 `Content-Encoding`、`Content-Type`、`Encryption`、`Crypto-Key` 头；VAPID、TTL 等头由调用方组合。

```moonbit
let legacy = @legacy_aesgcm.encrypt_legacy_aesgcm(
  subscription.p256dh[:],
  subscription.auth[:],
  payload[:],
)
```

### 基准测试

```bash
moon bench --target wasm
```

基准覆盖 VAPID/请求构造、加密请求构造和响应分类。

## v1.1 批量发送与运行质量

### 订阅序列化与过期检查

```moonbit
let json = @webpush.serialize_subscription(subscription)
let expired = subscription.is_expired_at(now_ms)
```

`serialize_subscription` 与 `parse_subscription` 可往返；`is_expired_at` 在订阅带有 `expirationTime` 且早于或等于给定时间时返回 `true`，没有过期时间则返回 `false`。

### 批量发送

```moonbit
let cache = @webpush.VapidTokenCache::new()
let items = [
  {
    subscription,
    vapid,
    payload: Some(payload),
    options: @webpush.SendOptions::new(),
  },
]
let settings = {
  vapid_cache: Some(cache),
  retry_policy: Some(@webpush.RetryPolicy::new()),
  max_concurrency: 4,
}
let result = @webpush.send_batch(transport, items, settings)
let successes = result.success_count()
```

每个 `BatchItem` 可以带不同的 VAPID 配置；`max_concurrency` 控制同时进行的投递数；单个订阅失败不会中断其他订阅，逐项结果保存在 `BatchResult.results`，并提供成功数、失败数、可重试数和失效订阅数统计。

可运行示例：

```bash
moon run --target wasm examples/batch_send
```

### 重试与缓存健壮性

- `Retry-After` 同时支持秒数和 HTTP-date（IMF-fixdate、RFC 850、asctime）；
- 指数退避支持可配置的 `jitter_ms`，避免大量客户端同时重试；
- `VapidTokenCache` 提供 `invalidate(config, endpoint)` 和 `prune_expired(now_ms)`；
- 缓存是进程内、调用方持有的结构，跨线程共享时仍需调用方同步。

## 当前范围

当前版本聚焦服务端发送协议层，不包含：

- 浏览器端 Service Worker 订阅代码和 PushManager；
- Push Service、FCM/APNs 直连；
- 通知模板、订阅存储、定时任务和持久化重试队列。

默认发送路径只使用 RFC 8291 `aes128gcm`；legacy `aesgcm` 仅在独立 `legacy_aesgcm` 包中提供。

## 参考与许可证

- 协议：RFC 8030、RFC 8291、RFC 8292、RFC 8188；
- 互操作行为参考：[web-push-libs/web-push](https://github.com/web-push-libs/web-push)（MIT）；
- 参考范围仅限公开行为、协议语义和互操作测试，不引入其源码；
- 本项目使用 [MIT License](LICENSE)。
