# moon_webpush MVP 技术文档

- 文档版本：0.1
- 日期：2026-12-16
- 状态：草案
- 相关文档：[项目申报书](README.md)、[赛事要求摘要](HACKATHON_REQUIREMENTS.md)、[技术方案版本路线](TECHNICAL_PLAN_VERSIONS.md)
- 目标读者：实现者、评审、联调方

## 1. 目标

本文件定义 moon_webpush 首期 MVP 的技术方案。目标是在 MoonBit 服务端提供一个可复用、可测试、无状态的标准 Web Push 发送库，完成以下闭环：

```text
PushSubscription
  -> 订阅字段与密钥校验
  -> VAPID JWT 与 Authorization 头
  -> RFC 8291 / RFC 8188 aes128gcm 载荷加密
  -> HTTP 请求构造
  -> Transport 发送
  -> Push Service 响应分类
  -> DeliveryResult / 订阅失效标记
```

消息仍由订阅 endpoint 对应的 Push Service 投递。本库不实现浏览器端订阅、Push Service、第三方通知 SaaS 或业务调度系统。

## 2. MVP 范围

### 2.1 首期必做

- 服务端发送协议层：
  - `PushSubscription` JSON 解析与校验
  - VAPID P-256 密钥、ES256 JWT、`Authorization` 头
  - RFC 8291 / RFC 8188 `aes128gcm` 加密
  - HTTP 请求构造
  - Push Service 响应分类与订阅失效标记
- 传输层：
  - `Transport` 抽象
  - native HTTP 适配器（复用现有 MoonBit HTTP 客户端，不自建 HTTP 栈）
  - 内存 Mock 适配器
- 工程交付：
  - 可运行示例
  - README（目标、安装、用法、可复现示例）
  - 单元测试、协议测试向量、Mock 集成测试
  - CI：检查、构建、测试
  - mooncakes.io 发布
  - MIT 许可证

### 2.2 MVP 不做

- 浏览器端 Service Worker、`PushManager`、订阅收集页面
- Push Service 本身
- FCM/APNs 直连
- 通知模板、多语言、业务变量渲染
- 订阅持久化、用户管理、定时任务、持久化重试队列
- JS Fetch 适配器（首期作为可选/后续）
- wasm-gc 宿主网络实现（首期不承诺具体适配器）
- 旧式 `aesgcm` 编码
- 自动删除订阅（库只返回失效标记，由应用层处理）

### 2.3 可选/后续

- JS Fetch 适配器，用于 Node.js/边缘 JS 运行时的服务端调用
- VAPID token 缓存
- 自动退避重试
- VAPID 密钥轮换辅助
- endpoint 主机白名单/策略钩子
- legacy `aesgcm` 兼容模块
- 更多运行时与观测能力

## 3. 设计原则

1. **协议层与传输层分离**：核心不依赖具体 HTTP 客户端，所有网络 I/O 通过 `Transport` 注入。
2. **核心优先纯函数**：订阅校验、VAPID 构造、加密、请求构造、响应分类应可脱离网络测试。
3. **无全局状态**：VAPID 配置、订阅、Transport 均由调用方传入；不在库内保存租户密钥、订阅或连接。
4. **HTTP 状态不抛异常**：Push Service 返回的 2xx/4xx/5xx 属于正常业务结果，返回结构化 `DeliveryResult`；输入、加密、传输错误才返回 `WebPushError`。
5. **不重复造底层**：密码学复用 MoonBit 现有库；HTTP 适配复用现有客户端；本库只做 Web Push 协议组合与适配。
6. **可验证优先**：协议测试向量优先于演示功能；任何加密和请求构造改动都必须有回归测试。
7. **边界明确**：库返回 `SubscriptionState`、`RetryHint` 和错误类别，不替应用层删除数据、调度重试或渲染通知。

## 4. 总体架构

### 4.1 分层

```text
+----------------------------------------------------+
| 应用层 / CLI / 示例                                 |
+----------------------------------------------------+
| moon_webpush 协议核心                               |
|  subscription -> vapid -> encryption                |
|               -> request -> response                |
+----------------------------------------------------+
| Transport（可注入）                                 |
|  native HTTP adapter / Mock adapter                 |
+----------------------------------------------------+
| 现有 MoonBit HTTP 客户端 / 测试替身                 |
+----------------------------------------------------+
```

### 4.2 模块职责

| 模块 | 输入 | 输出 | 说明 |
|---|---|---|---|
| `subscription` | 订阅 JSON / 结构体 | 校验后的 `PushSubscription` | endpoint、p256dh、auth、expirationTime |
| `vapid` | 私钥、subject、endpoint、当前时间 | JWT、Authorization 头 | 生成 ES256 JWT 与 `k` 公钥 |
| `encryption` | 订阅公钥、auth、payload、随机数 | 加密后的 body | RFC 8291 / RFC 8188 |
| `request` | 订阅、payload、VAPID、选项 | `HttpRequest` | 组装 URL、方法与 HTTP 头 |
| `response` | `HttpResponse` | `DeliveryResult` | 状态码分类、Retry-After、失效标记 |
| `transport` | `HttpRequest` | `HttpResponse` | 网络 I/O 抽象 |
| `native_http` | `HttpRequest` | `HttpResponse` | 复用现有 HTTP 客户端，禁止自动跟随重定向 |
| `mock` | 预设响应 | `HttpResponse` | 记录请求，支持确定性测试 |
| `client`（可选门面） | 发送参数 | `Result[DeliveryResult, WebPushError]` | 串起核心与 Transport |
| `cmd` / `examples` | 配置文件、密钥、订阅 | JSON 结果 | 可运行示例 |

### 4.3 数据流

1. 调用方传入订阅 JSON、payload、VAPID 配置、发送选项和 Transport。
2. `subscription` 解析 JSON 并校验字段。
3. `vapid` 计算 endpoint 的 origin、生成 JWT、生成 Authorization 头。
4. `encryption` 按 RFC 8291 加密 payload；空 body 与零字节明文分别处理。
5. `request` 构造 POST、请求头和 body。
6. `transport` 发送请求。
7. `response` 按状态码和响应头分类，返回 `DeliveryResult`。
8. 调用方根据 `subscription_state` 删除本地订阅记录，根据 `retryable` / `retry_after` 决定是否重试，根据 `outcome` 记录日志。

## 5. 协议细节

### 5.1 订阅

浏览器 `PushSubscription.toJSON()` 的结构：

```json
{
  "endpoint": "https://push-service.example/...",
  "expirationTime": null,
  "keys": {
    "p256dh": "base64url...",
    "auth": "base64url..."
  }
}
```

校验规则：

- `endpoint` 必须是 `https://` URL，能够解析出 origin；MVP 不自动跟随重定向。
- `keys.p256dh` 解码后必须是 65 字节未压缩 P-256 公钥（首字节 `0x04`）。
- `keys.auth` 解码后必须是 16 字节。
- `expirationTime` 允许为 `null`；MVP 只解析并暴露，不自动决定是否跳过订阅。
- 所有 base64url 解码必须严格，不能容忍非法字符；解码失败返回 `InvalidSubscription`。
- 可选扩展：endpoint 主机白名单由调用方或后续策略钩子提供；MVP 只强制 HTTPS。

### 5.2 VAPID

- 签名算法：ECDSA P-256 / SHA-256，JWS 的 `ES256`。
- JWT 头部：`{"alg":"ES256","typ":"JWT"}`。
- JWT claims：
  - `aud`：订阅 endpoint 的 origin（scheme + host + 非默认端口），不包含 path。
  - `exp`：Unix 秒；MVP 每次发送现签，建议 `now + 3600` 秒，且不超过 24 小时。
  - `sub`：联系 URI，必须是 `mailto:` 或 `https:`。
- 签名结果按 JWS 要求使用原始 `R || S` 64 字节格式，不用 DER；base64url 不带 padding。
- `Authorization` 头：

```text
Authorization: vapid t=<jwt>, k=<base64url(public_key)>
```

- 公钥 `k` 为 65 字节未压缩 P-256 点，base64url 编码。
- MVP 不做 token 缓存，每次发送重新生成 JWT；因此不存在按 `aud` 混用不同租户 token 的问题。
- 后续如果增加缓存，缓存键至少包含 `(aud, 密钥/租户标识, sub)`，并在 `exp` 前刷新，密钥变化时失效。

### 5.3 RFC 8291 / RFC 8188 加密

输入：

- 订阅的 `ua_public`：`p256dh` 解码后的 65 字节未压缩点；
- 订阅的 `auth`：16 字节认证密钥；
- 明文 `payload`；
- 随机生成的临时 P-256 密钥对和 16 字节 salt；
- 记录大小 `rs = 4096`。

算法：

```text
ecdh = ECDH(ephemeral_private_key, ua_public)

prk_key = HKDF-Extract(auth, ecdh)
key_info = "WebPush: info" || 0x00 || ua_public || as_public
ikm = HKDF-Expand(prk_key, key_info, 32)

prk = HKDF-Extract(salt, ikm)
cek = HKDF-Expand(prk, "Content-Encoding: aes128gcm" || 0x00, 16)
nonce = HKDF-Expand(prk, "Content-Encoding: nonce" || 0x00, 12)

body = salt                               # 16 bytes
    || big_endian_u32(rs)                # 4096 (network byte order)
    || 65                                 # idlen
    || as_public                          # 65 bytes
    || AES-128-GCM(cek, nonce, payload || 0x02)  # 含 16 字节 tag
```

说明：

- `payload || 0x02` 是 RFC 8188 最后一条记录的分隔符。
- `payload = None`：发送无 body 的请求，不设置 `Content-Encoding` / `Content-Type`。
- `payload = Some([])`：加密零字节明文，body 仍包含 header、加密后的 `0x02` 与 tag。
- `rs = 4096`，单记录；默认最大 body 4096 字节时，最大明文为 `4096 - 86 - 16 - 1 = 3993` 字节。实际 Push Service 可能限制更小，因此上限应可配置并返回明确错误。
- 每次发送使用新的临时密钥和 salt；测试可注入固定随机数用于 RFC 测试向量。
- 不得在日志中输出明文、私钥或派生密钥。

### 5.4 HTTP 请求

方法：`POST`，URL 为订阅 endpoint。

请求头：

| 头 | 值 | 说明 |
|---|---|---|
| `Authorization` | `vapid t=..., k=...` | 必需 |
| `TTL` | 非负整数秒 | 必需；MVP 默认 86400 |
| `Urgency` | `very-low` / `low` / `normal` / `high` | 可选；默认 `normal` |
| `Topic` | URL-safe base64 字符，长度 ≤ 32 | 可选，用于替换同主题旧消息 |
| `Content-Encoding` | `aes128gcm` | 仅有加密 body 时设置 |
| `Content-Type` | `application/octet-stream` | 仅有 body 时设置 |

约束：

- `TTL` 非法、`Urgency` 不在枚举内、`Topic` 超长或含非法字符时返回 `InvalidRequest`。
- `Content-Length` 由 Transport 或 HTTP 客户端设置。
- 空 payload 不设置 `Content-Encoding` / `Content-Type`；零字节加密 payload 仍然设置。
- 不自动跟随重定向；3xx 按非预期状态处理，避免把请求和加密 body 发往非预期主机。

### 5.5 响应分类

`DeliveryResult` 保留原始 HTTP 状态码，同时给出分类：

| 状态码 | `outcome` | `retryable` | `subscription_state` | 说明 |
|---|---|---|---|---|
| 2xx | `Success` | false | `Active` | Push Service 已接受 |
| 400 | `InvalidRequest` | false | `Unknown` | 请求格式错误 |
| 401 / 403 | `VapidRejected` | false | `Unknown` | VAPID 或发送方鉴权失败 |
| 404 | `SubscriptionNotFound` | false | `Invalid` | 订阅不存在或失效 |
| 408 | `Timeout` | true | `Unknown` | 请求超时 |
| 410 | `SubscriptionGone` | false | `Invalid` | 订阅已过期/取消 |
| 413 | `PayloadTooLarge` | false | `Unknown` | 载荷超过 Push Service 限制 |
| 429 | `RateLimited` | true | `Unknown` | 读取 `Retry-After` |
| 5xx | `ServerError` | true | `Unknown` | Push Service 暂时不可用 |
| 其他 3xx/4xx | `Unexpected` | false | `Unknown` | 保留原始状态码 |
| 其他 5xx | `ServerError` | true | `Unknown` | 可按通用服务器错误处理 |

`SubscriptionState` 只作为建议标记，不直接删除任何持久化数据。响应 body 只保留有限长度的错误摘要，避免记录过大或敏感内容。

## 6. 对外 API 草案

以下接口为设计示意，最终语法以 MoonBit 工具链实际版本为准。

### 6.1 核心类型

```moonbit
pub struct PushSubscription {
  endpoint : String
  expiration_time : Int64?
  p256dh : String        // 原始 base64url 字符串
  auth : String          // 原始 base64url 字符串
}

pub struct VapidConfig {
  private_key : Bytes    // P-256 私钥标量，32 字节
  subject : String       // mailto: 或 https:
}

pub enum Urgency {
  VeryLow
  Low
  Normal
  High
}

pub struct SendOptions {
  ttl : Int              // 默认 86400
  urgency : Urgency    // 默认 Normal
  topic : String?        // 默认 None
}

pub struct HttpRequest {
  method : String
  url : String
  headers : Map[String, String]
  body : Bytes?
}

pub struct HttpResponse {
  status : Int
  headers : Map[String, String]
  body : Bytes
}

pub struct DeliveryResult {
  status : Int
  outcome : ResponseOutcome
  retryable : Bool
  retry_after : RetryHint?
  subscription_state : SubscriptionState
  body_excerpt : String?
}
```

### 6.2 Transport

```moonbit
pub trait Transport {
  async fn send(self, request : HttpRequest) -> Result[HttpResponse, TransportError]
}
```

- `MockTransport`：按预设响应队列返回，记录收到的请求，支持精确断言。
- `NativeHttpTransport`：复用现有 MoonBit HTTP 客户端；配置超时、TLS、禁止自动重定向；不实现消息重试。
- 传输层只处理 HTTP；VAPID、加密、订阅语义仍在协议层。

### 6.3 发送入口

```moonbit
pub async fn send(
  transport : Transport,
  subscription : PushSubscription,
  payload : Bytes?,
  vapid : VapidConfig,
  options : SendOptions,
) -> Result[DeliveryResult, WebPushError]
```

处理流程：

1. 校验订阅与发送选项；
2. 生成 VAPID JWT 和 `Authorization`；
3. 生成临时密钥、salt，加密 payload（若有）；
4. 构造 `HttpRequest`；
5. 调用 `transport.send`；
6. 将 `HttpResponse` 分类为 `DeliveryResult`。

### 6.4 错误类型

```moonbit
pub enum WebPushError {
  InvalidSubscription(String)
  InvalidRequest(String)
  InvalidVapid(String)
  CryptoError(String)
  TransportError(TransportError)
}
```

- HTTP 4xx/5xx 不进入 `WebPushError`，而是 `DeliveryResult` 的 `outcome`；
- 输入、密钥、加密和网络层错误才返回 `WebPushError`；
- 所有对外函数不得因恶意输入产生 panic。

## 7. 错误与重试策略

- MVP 不自动重试，只返回：
  - `retryable`：429、5xx、408 为 true；
  - `retry_after`：解析 `Retry-After` 的 delta-seconds 和 HTTP-date 形式；无法解析时保留原始字符串。
- 调用方负责：
  - 对 `retryable` 的请求做退避；
  - 退避不能超过原消息 `TTL`；
  - 对重复投递做幂等/去重；
  - 对 `subscription_state = Invalid` 的订阅做本地清理。
- 库内不得自动重试，避免调用方无法控制总时延、费用、重复投递和任务调度。

## 8. 多租户与密钥管理

- 每个租户使用独立的 `VapidConfig`，由调用方在发送时传入；库不保存全局 VAPID 密钥。
- MVP 每次发送重新签发 VAPID JWT，不做跨租户缓存。
- 如果后续实现 token 缓存，必须：
  - 缓存键包含 `(aud, key_id/tenant_id, sub)`；
  - 在 `exp` 前刷新；
  - 密钥替换后使旧缓存失效；
  - 不允许只按 `aud` 复用 token。
- 私钥只存在于调用方的配置或密钥服务中；库不做密钥持久化。
- 后续可提供密钥轮换辅助函数，但不属于 MVP。

## 9. 安全设计

- endpoint 必须为 HTTPS；MVP 不自动跟随重定向。
- 严格解析 base64url、P-256 未压缩点、16 字节 auth，非法输入返回类型化错误。
- 每次发送使用新的临时 P-256 密钥和 16 字节 salt。
- 加解密、VAPID 签名使用 MoonBit 现有密码学库；不复用不安全的自写 PRNG。
- 不把私钥、明文 payload、共享密钥、JWT 签名中间值写入日志。
- 响应 body 只保留有限长度，防止日志膨胀。
- 调用方应校验订阅来源，防止不可信 endpoint 导致服务端发起任意 HTTPS 请求；后续可增加 endpoint allowlist 策略钩子。
- CI 不访问真实 Push Service；真实浏览器发送只做手动集成验证。

## 10. 测试计划

### 10.1 单元测试

- 订阅：
  - 合法 PushSubscription JSON；
  - 缺少字段、非法 base64url、非 HTTPS endpoint、P-256 点长度错误、auth 非 16 字节；
  - `expirationTime` 为 null 或整数。
- VAPID：
  - P-256 密钥导入/派生；
  - JWT header/claims（`aud`、`exp`、`sub`）；
  - `Authorization: vapid t=..., k=...` 格式；
  - 不同租户/密钥生成不同 `k` 与签名；
  - 非法 subject、过期时间、私钥长度。
- 加密：
  - RFC 8291 Appendix A 测试向量；
  - RFC 8188 相关向量；
  - 随机 payload 长度 0 到 3993 的加密/解密回环；
  - `None` 与 `Some([])` 的请求差异；
  - 超过上限返回 `PayloadTooLarge`；
  - 恶意 base64/点/长度为 0 的 auth 不得 panic。
- 请求：
  - 请求头集合、HTTP 方法、URL；
  - TTL 默认值与非法值；
  - Urgency/Topic 校验；
  - 空 body 与加密 body 的 header 差异。
- 响应：
  - 表驱动测试覆盖 2xx、400、401/403、404、408、410、413、429、5xx；
  - `Retry-After` 数字/HTTP-date；
  - `subscription_state` 与 `retryable`。

### 10.2 集成与互操作

- `MockTransport` 验证完整发送链路，不访问网络。
- `NativeHttpTransport` 只做薄适配测试；必要时通过可注入的 HTTP 客户端替身测试。
- VAPID JWT 用独立实现验签，检查 `aud`、`exp`、`sub`。
- 与 Node.js 的 `web-push` / `http_ece` 做互操作：
  - 我方生成的密文交由独立解密实现验证；
  - 互操作测试只作为可选 CI 作业，不依赖真实 Push Service。
- 真实浏览器订阅发送作为手动集成验证，记录步骤和结果，不作为自动 CI 的硬性条件。

### 10.3 CI

至少执行：

```text
moon check
moon build --target native
moon test
```

可选：

```text
moon fmt --check
```

CI 不读取真实私钥、不访问真实 Push Service。测试向量和 Mock 必须覆盖核心闭环。

## 11. 工程结构

建议目录：

```text
moon_webpush/
├── moon.mod
├── README.md
├── MVP_TECHNICAL_DESIGN.md
├── HACKATHON_REQUIREMENTS.md
├── LICENSE
├── src/
│   ├── subscription/
│   ├── vapid/
│   ├── encryption/
│   ├── request/
│   ├── response/
│   ├── transport/
│   ├── transport/native/
│   ├── transport/mock/
│   └── client/
├── examples/
│   └── send/
├── tests/
└── .github/
    └── workflows/
        └── ci.yml
```

约束：

- 协议核心不依赖 native 专用 I/O；纯函数模块保持可测试。
- native HTTP 适配器作为独立 package，避免核心包强制引入异步/网络依赖。
- Mock 适配器与测试向量放在测试可见的位置。
- 依赖优先复用现有 MoonBit 密码学库和 HTTP 客户端；最终依赖以后续 API 兼容性检查为准。

## 12. 实施顺序

| 阶段 | 内容 | 退出条件 |
|---|---|---|
| M0 | 初始化模块、LICENSE、CI、README 骨架 | `moon check`/CI 可运行 |
| M1 | 订阅解析、校验、错误类型 | 订阅单元测试通过 |
| M2 | VAPID 密钥、JWT、Authorization 头 | VAPID 测试通过，独立验签通过 |
| M3 | RFC 8291 加密、向量测试、空载荷差异 | RFC 向量与回环测试通过 |
| M4 | 请求构造、响应分类 | 状态码表驱动测试通过 |
| M5 | Transport 抽象、Mock、native HTTP 适配 | Mock 集成测试通过 |
| M6 | 发送入口、示例、README | 可运行示例可复现 |
| M7 | Node 互操作、手动浏览器验证、发布 | 0.1.0 发布到 mooncakes.io |

## 13. MVP 验收标准

- [ ] `PushSubscription` 解析与校验覆盖合法/非法输入。
- [ ] VAPID ES256 JWT 由独立实现验签通过，`aud`/`exp`/`sub` 正确。
- [ ] RFC 8291 Appendix A 测试向量通过；随机 payload 回环通过。
- [ ] 空 body 与加密零字节明文行为不同且有测试。
- [ ] 请求头、TTL/Urgency/Topic 校验正确。
- [ ] 响应状态码分类、`Retry-After`、订阅失效标记正确。
- [ ] Mock Transport 覆盖完整发送闭环。
- [ ] native HTTP 适配器复用现有客户端，无自建 HTTP 栈。
- [ ] 不自动重试、不自动删除订阅、不保存订阅/密钥。
- [ ] README 包含目标、安装、用法和可复现示例。
- [ ] CI 通过 `moon check`、`moon build --target native`、`moon test`。
- [ ] 发布到 mooncakes.io，使用 MIT 许可证。
- [ ] 真实浏览器验证记录为手动集成验证。

## 14. 风险与待定项

| 风险/待定项 | 影响 | 处理 |
|---|---|---|
| 现有密码学库 API 是否完整提供 P-256 ECDH、HKDF、AES-128-GCM、ES256 | 影响 VAPID 与加密实现 | 先做依赖能力验证；缺失原语再评估补充方案 |
| 现有 HTTP 客户端 API 与重定向/超时行为 | 影响 native 适配器 | 用薄适配器封装；显式禁止自动重定向 |
| 不同 Push Service 的 payload 上限和错误语义不同 | 影响验收和兼容 | 保留原始状态码、可配置载荷上限、测试表驱动分类 |
| 后续 token 缓存引入多租户串用风险 | 鉴权失败或跨租户发送 | MVP 不缓存；后续按 `(aud, key/tenant, sub)` 设计并有回归测试 |
| VAPID 签名格式（R||S 与 DER）差异 | Push Service 拒绝鉴权 | 使用独立 JWT 实现验签测试 |
| endpoint 主机不受限带来的 SSRF 风险 | 调用方安全 | 提醒调用方校验来源；后续提供 allowlist 策略 |
| 真实浏览器测试依赖账号、浏览器和 Push Service | CI 不稳定 | 仅作为手动集成验证，不进入硬性 CI |
| MoonBit 工具链或依赖库版本变化 | 构建失败 | 锁定依赖版本，CI 持续验证 |
