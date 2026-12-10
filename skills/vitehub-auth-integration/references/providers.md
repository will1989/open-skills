# 社交登录 Provider 清单

> 核对日期：2026-12-10。清单来自 Better Auth 官方源码目录 `packages/core/src/social-providers/`（ViteHub 通过 `socialProviders` 透传，不另建 provider）。
> 官方源码：https://github.com/better-auth/better-auth/tree/main/packages/core/src/social-providers
> 官方 OAuth 文档：https://www.better-auth.com/docs/concepts/oauth

## 内置 Provider（36 个，均为源码文件名即 provider id）

| 分类 | provider id |
|---|---|
| 社交 / 内容（12） | `google`、`github`、`apple`、`facebook`、`twitter`、`discord`、`linkedin`、`reddit`、`tiktok`、`twitch`、`spotify`、`vk` |
| 开发者 / 工具（12） | `gitlab`、`atlassian`、`cloudflare`、`vercel`、`linear`、`figma`、`notion`、`dropbox`、`slack`、`huggingface`、`railway`、`kick` |
| 亚太 / 游戏（5） | `kakao`、`naver`、`line`、`wechat`、`roblox` |
| 身份 / 商业 / 协作（7） | `microsoft`（源码文件名 `microsoft-entra-id.ts`，**注册 key 是 `microsoft`**）、`cognito`、`salesforce`、`paypal`、`polar`、`paybin`、`zoom` |

**数量说法要准确**：ViteHub 官方 Auth 文档没有给出 provider 数量；"30+"出自第三方信息聚合摘要。36 是 Better Auth 源码当前内置数量，使用前应复核官方源码，不要称其为 ViteHub 的官方承诺。

**provider key 必须从运行时映射读取**：`@better-auth/core/social-providers` 的 `socialProviders` 对象才是真实可用 key 集合（源码 `dist/social-providers/index.mjs`）。不要按文件名推断 key——`microsoft-entra-id.ts` 注册为 `microsoft`，写错会在首次请求时抛 `socialProviders[key] is not a function`（HTTP 500）。

## 通用配置形态

在 `server/auth.ts` 的 `defineAuth()` 中，provider 以 id 为键放在 `socialProviders` 下：

```ts
import { defineAuth } from 'vite-hub/auth'

export default defineAuth(({ env, requestOrigin }) => ({
  appName: 'Acme',
  baseURL: requestOrigin,
  secret: env.auth.secret.unseal(),
  socialProviders: {
    github: {
      clientId: env.auth.github.clientId,
      clientSecret: env.auth.github.clientSecret.unseal(),
    },
  },
}))
```

- 绝大多数 provider 只需 `clientId` + `clientSecret`。
- `apple` 另需 `teamId`、`keyId`、`privateKey`。
- `microsoft` 可指定 `tenantId`（单租户场景）。
- 其他 provider 的额外字段以官方 OAuth 文档为准，不臆造；需要 `scope` 时按目标平台实际支持的字段填写。

`baseURL` / `secret` / `secrets` 是 runtime-only，必须由回调返回；不要写成顶层静态字段。

##  OAuth 回调地址规则

- 默认 Auth Base Path 为 `/api/auth`，provider 回调路径为 `{basePath}/callback/{provider}`。
- 本地 dev server 默认端口 `3000`，例：`http://localhost:3000/api/auth/callback/github`。
- 线上填 `https://{你的域名}/api/auth/callback/{provider}`。
- 应用挂在子路径时（如 Nuxt `app.baseURL: '/app/'`），回调随之变为 `https://{域名}/app/api/auth/callback/github`。
- `baseURL` **只能是 origin**（scheme + host），不能带 path；Better Auth 在 `baseURL` 含 path 时会忽略 `basePath`。
- Origin 检查默认开启：`Origin` 不等于最终 `baseURL` 且不在 `trustedOrigins` 时，相关 POST 返回 `403 INVALID_ORIGIN`。

## 不在内置清单时

用 Better Auth 的 **Generic OAuth Plugin** 接入自定义 OAuth 2.0 / OIDC provider，而不是伪造一个内置 provider id。配置方法见官方 OAuth 文档 Generic OAuth 章节。

## 客户端发起登录

登录按钮通过 `useUserSession()` 返回的 `signIn.social({ provider: 'github', callbackURL: '/' })` 调用；服务端对应 **POST** `/api/auth/sign-in/social`（body: `{ provider, callbackURL }`），成功返回 `{ url, redirect: true }`。用 GET 访问该路径会得到 404。

ViteHub 在配置 `access.signIn` 为某个 provider 时，另提供链接式入口 `GET /api/auth/sign-in` 与 `GET /api/auth/sign-out`——这与 Better Auth 原生的 `/sign-in/social` 是两套不同路径，不要混用。
