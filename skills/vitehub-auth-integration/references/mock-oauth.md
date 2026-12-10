# 本地 Mock OAuth Provider（无真实凭证时的标准解法）

> 核对日期：2026-12-10。来源：实测 better-auth 1.7.30 `genericOAuth` 插件 + 自建本地 OAuth server，4/4 provider 端到端拿到 session。
> 完整可运行代码：`E:/WorkBuddyProducts/vitehub-auth-demo/mock-oauth/`

## 为什么需要它（第一性原理）

OAuth 2.0 授权码流程的本质是三方信任：`client`（应用）→ `authorization server`（Provider）→ `resource owner`（用户）。Provider 必须事先登记 client 才能发放 code——这是协议的安全根基，不是实现细节。

因此：**没有真实 OAuth App 凭证时，任何 `socialProviders` 里的 client_id 都是无效的**，Provider 会在授权页直接报 `401 invalid_client`（Google）、404（GitHub）、"client_id 格式非法"（Discord）。生成授权 URL 返回 200 只走完第一步，不代表登录可用。

解法不是编造凭证，而是**在本地实现一个符合 OAuth 2.0 的 authorization server**，用 `genericOAuth` 插件接入。三个端点齐全即为完整实现，不是伪造：
1. `GET /authorize` — 校验 client_id/redirect_uri/state，展示同意页，用户同意后带 code 回跳
2. `POST /token` — 校验 code（一次性）+ PKCE code_verifier，返回 access_token
3. `GET /userinfo` — 校验 Bearer token，返回用户资料（id/name/email/picture）

## 接入方式（server/auth.ts）

用 `genericOAuth` 替代 `socialProviders`，每个 provider 一份 config：

```ts
import { defineAuth } from 'vite-hub/auth'
import { genericOAuth } from 'better-auth/plugins'

const MOCK = 'http://localhost:3001'

export default defineAuth(() => ({
  appName: 'Demo',
  emailAndPassword: { enabled: true },
  plugins: [
    genericOAuth({
      config: ['github', 'google', 'discord', 'microsoft'].map(id => ({
        providerId: id,
        name: `${id} (Mock)`,
        clientId: `mock-${id}-client`,
        clientSecret: `mock-${id}-secret`,
        authorizationUrl: `${MOCK}/authorize?provider=${id}`,
        tokenUrl: `${MOCK}/token`,
        userInfoUrl: `${MOCK}/userinfo`,
        scopes: ['openid', 'profile', 'email'],
        pkce: true,
      })),
    }),
  ],
}))
```

关键字段（来自 `better-auth/dist/plugins/generic-oauth/types.d.mts`）：
- `providerId`：provider 唯一 id，与 `signIn.social({ provider })` 对应；前端和后端的 id 必须逐字一致
- `authorizationUrl` / `tokenUrl` / `userInfoUrl`：三个端点
- `pkce: true`（默认）：mock server 必须按 S256 校验 `code_verifier`
- `getUserInfo` / `mapProfileToUser`：userinfo 返回非标准结构时自定义映射
- `discoveryUrl`：OIDC provider 可用 discovery 自动发现端点

## Mock server 要点

- 授权端点收到 `state`、`code_challenge`、`redirect_uri`、`client_id` 后存储；用户同意时生成随机 code，带 `code` + `state` 回跳 redirect_uri。
- 令牌端点从 form body 读 `code` 与 `code_verifier`，校验 `sha256(verifier) base64url === code_challenge`，code 用后即删防重放。
- 用户信息端点从 `Authorization: Bearer <token>` 取 token 换用户；每个 provider 返回不同 user，便于验证账号隔离。
- state / code / token 存进程内存即可，重启失效对本地 demo 无影响。
- 每个 provider 用不同的 `clientId` / 用户池，避免账号串号。

## 端到端验收脚本（必须跑）

```js
// 1. sign-in/social 拿授权 URL + state cookie
// 2. POST authorize 同意 -> 302 callback?code=...&state=...
// 3. 带 code/state + state cookie 访问 callback -> 拿到 session cookie
// 4. 带 session cookie 访问 get-session -> 读到 user
```

判定：`get-session` 返回 `user` 对象才算通过；只看到授权 URL 或 302 不算。完整脚本见 demo 的 `mock-oauth/e2e-test.mjs`。

## 前端陷阱

- provider id 必须与 `genericOAuth.config[].providerId` 完全一致。实测踩坑：后端已改为 `microsoft`，前端仍写 `microsoft-entra-id`，点击按钮发往 `/api/auth/sign-in/social` 得到 404。
- 社交登录用 `useUserSession()` 返回的 `signIn.social({ provider, callbackURL })`，不要手写 URL；Better Auth 原生端点是 POST `/api/auth/sign-in/social`，GET 为 404。
