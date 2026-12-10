---
subject: "feat(auth): add 8BitGo account login"
title: "使用 8BitGo 账号登录石器时代"
---

- 网页版登录框新增「使用 8BitGo 账号登录」；玩家通过授权码 + PKCE 登录，授权只申请 `profile`，不申请邮箱或云存档权限。
- 服务器校验 8BitGo 用户令牌后，为首次登录者创建独立普通角色，不受手动建角开关或手动角色数量上限影响；后续登录回到同一角色和 Stone Age 服务器存档。账号文件只保存用户标识的 SHA-256 哈希，不保存 8BitGo 访问令牌。
- 登录按钮只在服务器配置 AppID 后出现。OAuth 回调页使用一次性 BroadcastChannel 返回授权码，并设置 no-store 与限制脚本来源的安全头。
- 启用前需在 8BitGo 开放平台创建应用，并在 Stone Age 服务器安全配置 AppID 与 AppKey；沙箱只允许拥有者和测试账号，所有玩家使用前还需通过上产审核。
