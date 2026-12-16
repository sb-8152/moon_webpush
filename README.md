# moon_webpush 项目申报书

- 项目名称：moon_webpush
- 项目方向：Web 与网络基础设施（Web Push）
- 项目类型：自主设计实现
- 开源许可证：MIT
- GitHub 仓库链接：https://github.com/sb-8152/moon_webpush

## 项目简介
moon_webpush 拟为 MoonBit 服务端补齐 Web Push 发送链路。MoonBit 现有密码学库提供 P-256、HKDF、AES-GCM 等原语，但缺少把 RFC 8030/8291/8292 串起来的发送层；目前未发现完整的 Web Push 发送库，本项目做协议组合与适配，不重复实现底层原语。消息仍经订阅 endpoint 对应的 push service 投递，但无需嵌入 Node.js，也无需调用其他语言的推送库或第三方通知 SaaS。

## 项目方向与通用性说明
项目方向为 Web 与网络基础设施（Web Push）。Web Push 是 IETF 标准协议，适用于 PWA、Web 后台、SaaS 通知和运维告警。方案不绑定具体 HTTP 客户端或运行时实现：协议层负责订阅、VAPID、加密和响应语义，I/O 通过 Transport 注入。首期拟提供 native HTTP 与 Mock 适配，JS Fetch 与 wasm-gc 宿主网络作为可选能力或后续计划。

## 实现路径与技术理解
实现上拟复用 MoonBit 现有密码学库，自行实现 subscription、vapid、encryption、request、response 五个协议模块；HTTP 不重造，通过 Transport 适配现有 HTTP 客户端。验证拟以 RFC 8291 Appendix A、RFC 8188 测试向量、加解密回环、VAPID JWT 校验和 Node web-push 互操作为主，真实浏览器订阅作为手动集成验证。主要难点是 VAPID 多租户缓存隔离、aes128gcm 记录边界和 push service 错误语义，这些边界会单独测试。

## 预期使用场景
1. PWA 通知：用户授权后，前端把订阅 JSON 保存到后端；评论、订单或安全告警触发服务端发送，Service Worker 展示通知；应用根据库返回的失效标记删除本地订阅记录。
2. 多租户通知服务：每个租户配置独立 VAPID 密钥；后台按 TTL、Topic、Urgency 调用发送接口，token 缓存按租户隔离，应用层记录投递结果并处理重试。
3. 无 Node.js 的运维工具：CLI、边缘函数或 CI 任务读取订阅和密钥，部署失败时直接发送告警，并根据返回结果设置退出码，不引入 Node/Python 运行时。

## 拟实现的核心功能
- 订阅：解析 endpoint、expirationTime、keys.p256dh、keys.auth；校验 HTTPS、P-256 未压缩公钥、base64url 编码及 16 字节 auth；支持序列化。
- VAPID：生成/导入 P-256 密钥；按 aud、exp、sub 生成 ES256 JWT 与 Authorization 头；token 缓存可选，启用时缓存键包含 (aud, 密钥/租户标识, sub)，在 exp 前刷新，密钥变化时失效。
- 加密与发送：按 RFC 8291/8188 使用 ECDH、HKDF、AES-128-GCM；区分钟无消息体与加密零字节明文，校验载荷上限；构造 POST 并设置 Content-Encoding、Content-Type、TTL、Urgency、Topic。
- 响应与重试：首期映射 2xx、400、401/403、404、410、413、429、5xx，返回结构化错误、订阅失效标记和 Retry-After；退避重试作为可选能力，须受 TTL 约束，应用层负责幂等和去重。
- 传输与验证：首期提供 Transport 抽象、native HTTP 适配和 Mock；JS Fetch 适配器可选。测试覆盖 RFC 8291 Appendix A、RFC 8188 向量、加解密回环、VAPID JWT 校验及与 Node web-push 的互操作，真实浏览器测试为手动验证。

## 交付与边界
交付物：发布到 mooncakes.io 的库、README（目标、安装、用法、可复现示例）、可运行示例、CI（检查/构建/测试）和完整测试。
首期不实现浏览器端 Service Worker 订阅代码、Push Service、FCM/APNs 直连、通知模板、订阅持久化与定时调度；旧式 aesgcm 留作后续兼容项。单次发送内的 429/5xx 退避重试属于可选库能力，跨请求的持久化调度由应用层负责。

## 项目来源与参考说明
本项目为自主设计实现，未直接移植第三方项目代码。协议依据 RFC 8030、RFC 8291、RFC 8292、RFC 8188；互操作测试对照 web-push-libs/web-push（https://github.com/web-push-libs/web-push，MIT）的公开行为和测试向量，不引入其源码。README 将按验收要求注明参考项目、链接、许可证和参考范围。

---

# moon_webpush 项目说明

## 项目目标

moon_webpush 是 MoonBit 的 Web Push 发送库，当前 v1.0 实现服务端发送闭环：

- PushSubscription JSON 解析与字段校验；
- VAPID P-256 密钥、ES256 JWT 与 `Authorization` 头；
- RFC 8291 / RFC 8188 `aes128gcm` 载荷加密；
- 请求头构造（Authorization、TTL、Urgency、Topic、Content-Encoding）；
- Push Service 响应分类、Retry-After 和订阅失效标记；
- `Transport` 抽象、内存 Mock 和 native HTTP 适配器；
- 多租户 VAPID token 缓存（按 origin、密钥标识、subject 隔离）；
- 可选重试策略（408/429/5xx，受 TTL 和 Retry-After 约束）；
- endpoint 主机白名单校验；
- 服务端 JS Fetch 适配器；
- wasm-gc / 宿主注入的 `CallbackTransport`；
- 超时包装器 `TimeoutTransport`；
- VAPID 密钥对生成与轮换辅助；
- 可选 legacy `aesgcm` 兼容模块（独立 package）；
- 基准测试；
- 可运行示例、CLI 和自动化测试。

库内不保存订阅、私钥或重试队列；网络 I/O 通过 `Transport` 注入。VAPID token 缓存使用调用方创建的 `VapidTokenCache`。

## 环境要求

- MoonBit 工具链：`0.1.20261207` 或更新版本；
- 测试当前可在 `wasm` 目标运行；
- 使用 native 测试或 native HTTP 适配器时，需要本机有 C 编译器（`cc`/`gcc`/`clang`）。

## 安装

从 mooncakes.io 安装（发布后可用）：

```bash
moon add sb-8152/moon_webpush
```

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

示例源码在 `examples/mock_send/main.mbt`。它解析一个浏览器 PushSubscription、构造 VAPID 配置、加密 payload，并通过 `MockTransport` 返回 201。真实发送时将 `MockTransport` 换成 `NativeHttpTransport`：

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

## 库 API 概览

- `parse_subscription(text)`：解析并校验 PushSubscription JSON；
- `VapidConfig::new(private_key, subject)`：构造 VAPID 配置；
- `SendOptions::new()`：默认 TTL、Urgency、Topic 和 `allowed_hosts`；
- `build_request(...)`：构造 HTTP 请求，可单独测试；
- `build_request_cached(...)`：使用 VAPID token 缓存构造请求；
- `send(transport, subscription, payload, vapid, options)`：异步发送入口；
- `send_cached(...)`：带 VAPID token 缓存的异步发送；
- `send_with_retry(..., RetryPolicy::new())`：可选重试发送；
- `VapidTokenCache`：按 origin、密钥指纹、subject 隔离的内存 token 缓存；
- `RetryPolicy`：最大尝试次数、退避延迟和 Retry-After 策略；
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

- PushSubscription 合法/非法输入；
- VAPID JWT 生成、签名校验和 claims；
- RFC 8291 Appendix A 官方测试向量；
- 加密空载荷与零字节明文的差异；
- 请求头和发送选项校验；
- 响应状态码、Retry-After 和订阅失效标记；
- MockTransport 的异步发送闭环；
- VAPID token 缓存的跨路径复用、租户隔离、subject 隔离和过期刷新；
- 可选重试：临时错误重试、最大尝试次数、TTL 限制、Retry-After；
- endpoint 主机白名单；
- JS Fetch 方法映射、宿主回调 Transport、超时 Transport；
- VAPID 密钥对生成与签名配置；
- legacy `aesgcm` draft-04 测试向量。

CI 位于 `.github/workflows/ci.yml`，覆盖检查、格式、构建和测试。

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

重试只针对 408、429 和 5xx；等待时间受 `TTL` 约束，并优先尊重 `Retry-After`。库不提供持久化重试队列或定时调度。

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
