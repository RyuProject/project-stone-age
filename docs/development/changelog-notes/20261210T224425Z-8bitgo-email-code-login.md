---
subject: "feat(auth): require 8BitGo email-code login"
title: "Stone Age Online 改用 8BitGo 邮箱验证码登录"
---

- 多角色网页登录只提供「8BitGo 邮箱验证码登录」；玩家在 8BitGo 页面输入邮箱和验证码，首次授权后自动创建普通角色并绑定该账号的服务器存档。
- 网页缺少 OAuth 配置、使用非 WSS 连接或从原生客户端进入时明确报错并停止登录；单机本地玩法不受影响。
- 服务端拒绝旧 PIN 登录、手动建角和未登录的角色列表查询；未绑定 8BitGo 身份的旧设备令牌会被撤销。首次 OAuth 用户不会继承已有角色的管理员权限。
