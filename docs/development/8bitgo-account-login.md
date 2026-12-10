# 8BitGo 账号登录

网页版的角色登录支持 8BitGo OAuth 授权码 + PKCE。浏览器只请求 `profile`，SDK 把一次性授权码和 PKCE verifier 通过 WSS 交给游戏服务器；服务器在受保护的环境变量中读取 AppKey，向固定的 `https://8bitgo.com/api/oauth/token` 兑换令牌，再通过 `https://8bitgo.com/api/open/v1/me` 校验身份后才允许建档或登录。AppKey 和 OAuth access token 都不会发给浏览器或写进游戏账号文件；账号文件只保存 8BitGo 用户标识的 SHA-256 哈希。

每个首次登录的 8BitGo 账号获得独立普通角色，管理员权限不会从其他角色继承。已通过 8BitGo 验证的首次登录不受手动建角开关影响。设备记住的是游戏服务器签发的随机设备令牌，和 8BitGo access token 分开。

Stone Age Online 的多角色登录只使用「8BitGo 邮箱验证码登录」，不会显示角色列表、PIN 或手动建角入口。玩家在 8BitGo 授权页填写邮箱、接收并输入验证码，确认 `profile` 授权后即可进入游戏；首次成功时服务器按稳定的 8BitGo 用户标识哈希自动创建普通角色，后续登录回到该角色和同一份 Stone Age 服务器存档。首次 OAuth 登录永远不会继承任何现有角色的管理员权限。

登录只在 HTTPS 网页通过 WSS 连接、且服务器同时配置 AppID 与 AppKey 时启用。非网页客户端、缺少配置或非 WSS 连接会显示明确错误并拒绝登录；旧 PIN 登录、设备令牌和角色列表 RPC 也会被服务器拒绝。单机本地玩法不经过多角色登录，因此仍可照常开始。

## 开放平台应用

- 应用类型：机密客户端（必须由服务器保存 AppKey；不能把 AppKey 放入网页或 SDK）。
- 回调地址：`https://stoneage.8bitgo.com/8bitgo-oauth-callback.html`。
- 申请权限：`profile`。不要申请 `saves.read` 或 `saves.write`；登录不需要云存档权限。
- 游戏 SDK 只收一次性授权码；Stone Age 服务器只接受该应用签发、带 `profile` scope 的用户令牌。
- 沙箱应用只允许应用拥有者和最多 5 个测试账号授权；对所有玩家开放前需通过上产审核。

生产服务通过环境变量启用登录：

```sh
STONEAGE_8BITGO_CLIENT_ID=<开放平台 AppID>
STONEAGE_8BITGO_APP_KEY=<开放平台 AppKey；仅放服务器环境，不进仓库>
STONEAGE_8BITGO_REDIRECT_URI=https://stoneage.8bitgo.com/8bitgo-oauth-callback.html
```

`STONEAGE_8BITGO_REDIRECT_URI` 可省略，默认值即上面的正式回调地址。缺少 AppID、AppKey 或使用不安全回调地址时，服务器不会提供可用登录配置；客户端会保留错误说明，不提供 PIN 兜底。
