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
