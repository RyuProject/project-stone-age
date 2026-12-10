# 8BitGo 账号登录

网页版的角色登录支持 8BitGo OAuth 授权码 + PKCE。浏览器只请求 `profile`，SDK 在内存中短暂持有 access token，再通过 WSS 交给游戏服务器；服务器向固定的 `https://8bitgo.com/api/open/v1/me` 校验令牌后，才允许建档或登录。游戏账号文件保存 8BitGo 用户标识的 SHA-256 哈希，不保存 OAuth access token。

每个首次登录的 8BitGo 账号获得独立普通角色，管理员权限不会从其他角色继承。服务器关闭新建角色时，未绑定账号也会被拒绝。设备记住的是游戏服务器签发的随机设备令牌，和 8BitGo access token 分开。

## 开放平台应用

- 应用类型：公开客户端（PKCE）。
- 回调地址：`https://stoneage.8bitgo.com/8bitgo-oauth-callback.html`。
- 申请权限：`profile`。不要申请 `saves.read` 或 `saves.write`；登录不需要云存档权限。
- 游戏 SDK 只接受该应用签发、带 `profile` scope 的用户令牌。

生产服务通过环境变量启用登录：

```sh
STONEAGE_8BITGO_CLIENT_ID=<开放平台 AppID>
STONEAGE_8BITGO_REDIRECT_URI=https://stoneage.8bitgo.com/8bitgo-oauth-callback.html
```

`STONEAGE_8BITGO_REDIRECT_URI` 可省略，默认值即上面的正式回调地址。没有 AppID 时，服务器不向客户端显示 8BitGo 登录入口。
