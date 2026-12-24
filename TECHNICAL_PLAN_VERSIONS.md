# moon_webpush 技术方案版本路线

- 文档版本：0.1
- 日期：2026-12-16
- 状态：v1.0 已实现
- 实现状态：v0.1、v0.2、v0.3、v1.0 已实现；v1.1 扩展见 README 和 CHANGELOG
- 相关文档：
  - [项目说明](README.md)
  - [赛事要求摘要](HACKATHON_REQUIREMENTS.md)
  - [v0.1 最小 MVP 技术设计](MVP_TECHNICAL_DESIGN.md)

本文件把 moon_webpush 的后续实现拆成多个递进版本。核心架构在所有版本中保持不变：

```text
协议核心（无 I/O）
  subscription -> vapid -> encryption -> request -> response
Transport（可注入）
  native HTTP / Mock / JS Fetch / wasm-gc 宿主适配
```

版本演进只做增量能力，不重写协议核心，不在库内保存订阅数据，不把浏览器端与业务层拉进包里。

## 版本总览

| 版本 | 定位 | 核心新增 | 明确不包含 |
|---|---|---|---|
| v0.1 | 最小 MVP | 完整服务端发送闭环、native HTTP + Mock、CLI 示例、基础测试与 CI | token 缓存、自动重试、JS Fetch、wasm-gc、legacy aesgcm |
| v0.2 | 可靠发送与多租户 | 多租户 VAPID 缓存、可选重试、endpoint 策略、互操作与可观测性 | JS Fetch、wasm-gc、legacy aesgcm |
| v0.3 | 多运行时 | JS Fetch 适配器、wasm-gc 宿主 Transport、超时/取消、多目标测试 | 浏览器端发送、Push Service、legacy aesgcm |
| v1.0 | 稳定版 | API 稳定、可选 legacy aesgcm 模块、密钥轮换辅助、基准与发布 | 浏览器端代码、FCM/APNs 直连、通知模板、订阅存储与调度 |

## 版本演进原则

- **协议核心不依赖传输层**：`subscription`、`vapid`、`encryption`、`request`、`response` 可以脱离网络独立测试。
- **全局无状态**：VAPID 配置、订阅、缓存、Transport 都由调用方创建或注入。
- **HTTP 状态不抛异常**：4xx/5xx 是正常响应分类，不进入错误异常通道。
- **增量兼容**：后续版本不改变 v0.1 的发送入口语义；新增能力通过可选参数、独立模块或新适配器提供。
- **不重复底层**：密码学复用 MoonBit 现有库；HTTP 复用现有客户端；版本扩展不引入自建 HTTP 栈。
- **提交必须真实**：本文件中的提交切分是开发建议，不代表已经有对应 Git 记录；每个版本仍需真实实现、测试和提交。

# v0.1 最小 MVP

## 目标

用最小可用范围完成服务端 Web Push 发送闭环，能够把一个合法的 PushSubscription 和 payload 发送到真实 Push Service，并得到结构化的响应分类。

v0.1 必须能独立使用，而不是只给后续版本做占位接口。

## 范围

### 必做

- `PushSubscription` JSON 解析与校验
- VAPID P-256 密钥生成/导入、ES256 JWT、`Authorization` 头
- RFC 8291 / RFC 8188 `aes128gcm` 载荷加密
- 空 body 与加密零字节明文的区分
- HTTP 请求构造：`Content-Encoding`、`Content-Type`、`TTL`、`Urgency`、`Topic`
- `Transport` 抽象
- native HTTP 适配器（复用现有 MoonBit HTTP 客户端）
- Mock 适配器
- 响应分类：2xx、400、401/403、404、408、410、413、429、5xx
- 结构化 `DeliveryResult`、`SubscriptionState`、`RetryHint`
- 可运行示例、README、CI、MIT 许可证
- 发布到 mooncakes.io

### 不做

- VAPID token 缓存
- 自动重试/退避
- JS Fetch 适配器
- wasm-gc 宿主网络实现
- 旧式 `aesgcm`
- endpoint 主机白名单
- 浏览器端 Service Worker、Push Service、FCM/APNs 直连
- 通知模板、订阅持久化、定时任务

## 技术方案

直接采用 [v0.1 最小 MVP 技术设计](MVP_TECHNICAL_DESIGN.md)：

- 协议核心为纯函数模块；
- VAPID 每次发送现签，不使用缓存；
- 加密使用临时 P-256 密钥与随机 salt；
- 网络 I/O 只通过 `Transport`；
- native 适配器只封装现有 HTTP 客户端，不实现 HTTP 协议栈；
- 4xx/5xx 返回 `DeliveryResult`，不抛异常；
- 库不自动删除订阅，只返回 `SubscriptionState`。

## 验收

- RFC 8291 Appendix A 与 RFC 8188 测试向量通过；
- 订阅、VAPID、加密、请求、响应分类均有单元测试；
- Mock Transport 覆盖完整发送闭环；
- 空 body 与加密零字节明文行为测试通过；
- 示例可运行、README 可复现；
- CI 执行 `moon check`、`moon build --target native`、`moon test`；
- 可发布到 mooncakes.io；
- 真实浏览器订阅作为手动集成验证，不进入硬性 CI。

## 建议提交切分（v0.1）

以下为真实开发时的提交建议，每个提交都包含对应实现/测试/文档，不拆分空提交：

1. `chore: initialize moon_webpush module, license, and CI`
2. `feat: add PushSubscription parsing and validation`
3. `feat: add VAPID P-256 key import and derivation`
4. `feat: add VAPID ES256 JWT and Authorization header`
5. `feat: implement RFC 8291 aes128gcm encryption with test vector`
6. `feat: add Web Push request builder and header validation`
7. `feat: add response classification and retry hints`
8. `feat: add Transport trait, Mock transport, and native HTTP adapter`
9. `feat: add sending API and CLI example`
10. `test: complete MVP tests, examples, and README docs`

按这个切分，v0.1 完成时可以达到至少 10 个有效 commit。

# v0.2 可靠发送与多租户

## 目标

在 v0.1 的发送闭环上增加可靠性和多租户能力，适合真实后端长期使用。

## 新增能力

### 1. 多租户 VAPID token 缓存

- 增加可选 `TokenCache` 抽象；
- 缓存键至少包含：
  - `aud`
  - 密钥标识或租户标识
  - `sub`
- 在 `exp` 前刷新；
- 密钥变化时使对应缓存失效；
- 不允许只按 `aud` 缓存；
- 缓存由调用方注入，库不使用全局静态缓存。

### 2. 可选重试策略

- 提供 opt-in 的重试辅助，不在基础 `send` 内默认重试；
- 只对可重试结果生效：408、429、5xx；
- 尊重 `Retry-After`；
- 重试窗口不能超过原消息 `TTL`；
- 应用层负责幂等和重复投递处理；
- 不引入后台任务队列或定时调度。

### 3. endpoint 策略

- HTTPS 校验之外，增加可选 host allowlist；
- 明确不自动跟随重定向；
- 由调用方配置允许的 Push Service 主机，降低 SSRF 风险。

### 4. 互操作与可观测性

- 与 Node.js `web-push` / `http_ece` 做双向互操作；
- 真实浏览器发送写入手动验证文档；
- 提供发送结果与错误分类的可选回调/指标钩子；
- 日志不得包含私钥、明文 payload、共享密钥和 JWT 签名中间值。

### 5. 测试扩展

- 多租户缓存隔离测试；
- 密钥轮换后的缓存失效测试；
- 重试/TTL/Retry-After 测试；
- 主机白名单和重定向拒绝测试；
- Windows/Linux/macOS CI 矩阵（视工具链支持）。

## 不做

- JS Fetch 适配器
- wasm-gc 宿主网络
- 旧式 `aesgcm`
- 浏览器端代码
- Push Service、通知模板、订阅存储和定时调度

## 验收

- 不同租户使用同 `aud` 时不会串用 token；
- 密钥变化后旧 cache 不再命中；
- 429/5xx 重试受 TTL 和 Retry-After 约束；
- 主机不在 allowlist 时在发送前拒绝；
- Node 互操作测试通过（可放在可选 CI 作业）；
- v0.1 全部测试仍然通过。

## 建议提交切分（v0.2）

11. `feat: add tenant-aware VAPID token cache`
12. `feat: add opt-in retry policy with TTL and Retry-After bounds`
13. `feat: add endpoint policy and observability hooks`
14. `test: add Node interop and browser manual verification docs`

# v0.3 多运行时

## 目标

在不改变协议核心的前提下，把服务端发送能力扩展到更多运行时。重点是“宿主注入网络”，不是把库改成浏览器端发送。

## 新增能力

### 1. JS Fetch 适配器

- 面向 Node.js、边缘 JS 运行时等**服务端**环境；
- 使用宿主提供的 `fetch` 实现 `Transport`；
- 不用于浏览器页面直接发送 Web Push；
- 不实现 Service Worker 订阅逻辑。

### 2. wasm-gc 宿主 Transport

- 协议核心可编译到 wasm-gc；
- 不在库内实现 wasm-gc 的网络栈；
- 由宿主提供 `Transport` 实现并注入；
- 文档说明宿主需要提供的能力、超时和错误映射。

### 3. 超时与取消

- 统一 `HttpRequest` 的超时与取消语义；
- 各适配器在超时后返回可分类的传输错误；
- 不自动重试，避免与 v0.2 重试策略冲突。

### 4. 多目标测试

- 协议核心在 native/js/wasm-gc 的编译与单元测试；
- JS Fetch 适配器使用测试替身或本地测试服务；
- wasm-gc 用注入的 Mock/宿主 Transport 验证调用路径；
- 不要求 CI 访问真实 Push Service。

## 不做

- 浏览器 Service Worker、PushManager、通知权限界面
- Push Service、FCM/APNs 直连
- 旧式 `aesgcm`
- 订阅存储、业务调度和通知模板

## 验收

- JS Fetch 适配器可以在服务端 JS 环境发送请求；
- wasm-gc 通过注入 Transport 完成请求构造与响应分类；
- 三个后端的协议核心测试结果一致；
- 不引入新的 HTTP 协议栈或浏览器专用依赖；
- v0.1/v0.2 的 native 行为不变。

## 建议提交切分（v0.3）

15. `feat: add server-side JS Fetch transport adapter`
16. `feat: add wasm-gc host transport contract and tests`

# v1.0 稳定版

## 目标

把核心 API 固定下来，补齐生态兼容与性能/发布能力。

## 新增能力

### 1. 可选 legacy aesgcm 兼容模块

- 作为独立 package 提供，不塞进核心；
- 首期核心仍然只走 RFC 8291 `aes128gcm`；
- 明确标注兼容性范围和停止维护条件。

### 2. VAPID 密钥轮换辅助

- 提供生成、导入、切换和缓存失效的辅助接口；
- 轮换语义与多租户缓存键保持一致；
- 不保存私钥，不做密钥托管。

### 3. 基准与性能

- 加密、请求构造、响应分类的基准；
- 大 payload 上限、异常路径和内存开销测试；
- 基准不把网络延迟混入协议层耗时。

### 4. API 稳定性

- 发送入口、错误类型和 `Transport` 接口冻结；
- 新增能力保持向后兼容；
- 提供从 v0.1/v0.2/v0.3 到 v1.0 的迁移说明；
- 发布到 mooncakes.io 的 1.0 版本。

## 不做

- 浏览器端代码
- Push Service
- FCM/APNs 直连
- 通知模板、订阅存储、定时调度、持久化队列

## 验收

- 所有历史测试通过；
- 公开 API 冻结并有示例；
- benchmark 可复现；
- legacy 模块不污染核心依赖；
- 发布文档包含限制、许可证和参考说明。

## 建议提交切分（v1.0）

17. `feat: add optional legacy aesgcm compatibility module`
18. `feat: add key rotation helpers and performance benchmarks`
19. `chore: freeze public API and release 1.0.0`

# 版本间兼容性与提交规则

- 协议核心接口以 v0.1 为基线，后续版本只做增量扩展。
- `Transport`、`HttpRequest`、`HttpResponse`、`DeliveryResult` 的语义保持稳定。
- 新增缓存、重试、JS Fetch、wasm 支持都作为可选能力，不影响基础发送路径。
- 每个版本必须有对应测试和文档；不能靠空提交、重复提交或没有实际内容的 commit 凑数。
- v0.1 完成 10 个真实功能切片后，已完成赛事对“不少于 10 个有效 commit”的要求；后续版本继续累积真实开发记录。
- 版本计划不改变申报书的边界：库只做服务端发送协议层，不实现浏览器端、Push Service、FCM/APNs 直连、通知模板和订阅调度。
