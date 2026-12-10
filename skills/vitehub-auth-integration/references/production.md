# 生产配置与排错

> 核对日期：2026-12-10。来源：https://vitehub.dev/docs/auth/configure 、 https://vitehub.dev/docs/auth/get-started

## 持久化：上线前必须处理

默认行为：开发服务器使用内存存储；生产构建报 `AUTH_C0063`。内存存储重启即丢用户与会话，且多实例之间不共享。

**方案一：app Database（推荐）**

安装依赖并执行迁移：

```bash
pnpm add @vite-hub/database
pnpm add -D drizzle-kit@1.0.0-rc.6
pnpm vitehub database generate
pnpm vitehub database migrate
```

在 Definition 中内联写入（必须 inline，Vite 集成才能读取）：

```ts
import { defineAuth } from 'vite-hub/auth'
import { authDatabase } from 'vite-hub/auth/database'

export default defineAuth({
  database: authDatabase(),
  emailAndPassword: { enabled: true },
})
```

- 默认使用 `default` Database；命名库用 `authDatabase('auth')`。
- `database: false` 与 `authDatabase()` 同用会构建失败 `AUTH_DATABASE_DISABLED`。
- 表缺失报 `AUTH_R0019`，不会回退到内存。
- `authDatabase()` 使用 Relations v2 adapter；`better-auth` 与 `@better-auth/drizzle-adapter` 要同版本、一起升级。
- `serial` / `false` 之类 generateId 值不被接受，报 `AUTH_C0053`。

**方案二：stateless preset（仅纯社交登录、无数据库）**

```ts
import { defineAuth } from 'vite-hub/auth'
import { stateless } from 'vite-hub/auth/presets'

export default defineAuth(({ env, requestOrigin }) => ({
  baseURL: requestOrigin,
  preset: stateless({ maxAge: '7d' }),
  socialProviders: { github: { clientId: '…', clientSecret: '…' } },
}))
```

session 存在加密 cookie 中，可跨重启与多副本。所有实例必须使用同一 secret。启用后不能同时声明 `database`、`secondaryStorage`、`emailAndPassword.enabled` 或会存数据的插件，分别报 `AUTH_C0044` / `C0045` / `C0046` / `C0047`，preset 自设字段冲突报 `AUTH_C0048`。

**方案三：自定义 Better Auth adapter**——从 Definition 回调返回 `database` 或 `secondaryStorage` adapter。静态对象里只接受 `authDatabase()` 或 `"memory"`，写 `true` / `{ name }` / `{ store }` 会在构建或加载时报 `AUTH_C0014` / `C0017` / `C0021` / `C0024` / `C0061` / `C0062`。

## 会话密钥

- 可读取的环境变量：`VITEHUB_SECRET`、`BETTER_AUTH_SECRET`、`BETTER_AUTH_SECRETS`、`AUTH_SECRET`；也可来自 Cloudflare bindings。
- 部署设置了 `VITEHUB_SECRET` 时无需另配 Better Auth secret；两者都配置时 Better Auth secret 优先。
- 未配置密钥：开发环境用开发默认值，生产构建/服务报错 `AUTH_SECRET_MISSING`。
- 根密钥短于 32 字符报 `AUTH_R0016`。
- 轮换 `VITEHUB_SECRET` 会让所有会话登出。

## Origin 与代理

- 默认逐个请求校验 `Origin` 是否等于最终 `baseURL` 或列在 `trustedOrigins`；带会话 cookie 的 POST、带 Origin 的登录/注册 POST 不匹配时返回 `403 INVALID_ORIGIN`。
- ViteHub 在 dev、test、production 都保持检查；不要为了绕过测试失败而关闭。确需关闭用 `advanced.disableOriginCheck: true`，但要知道风险。
- `baseURL` 优先取 `vitehub({ publicUrl })` / `VITEHUB_PUBLIC_URL`，未设置才使用请求 origin。
- 代理终止 TLS 时：`vitehub({ trustProxy: true })`（代理会发送 Host 头）或 `advanced.trustedProxyHeaders: true`（从第一个 `X-Forwarded-Proto` / `X-Forwarded-Host` 读取 origin）。`publicUrl` 优先级更高。
- **安全警告**：只有你控制的代理会设置这些 header 时才开启；否则客户端可自行发送 header 选择回调 URL 与邮件链接的 origin。

## 常见错误码速查

| 错误 | 含义 | 处理 |
|---|---|---|
| `AUTH_C0063` | 生产环境仍使用内存存储 | 配置 `authDatabase()` / `stateless()` / 自定义 adapter |
| `AUTH_SECRET_MISSING` | 生产缺密钥 | 设置 `VITEHUB_SECRET` 或 `BETTER_AUTH_SECRET` |
| `AUTH_R0016` | 根密钥 < 32 字符 | 换成 ≥32 字符的随机值 |
| `AUTH_R0019` | 数据库缺少 Better Auth 表 | 执行 database generate + migrate |
| `AUTH_DATABASE_DISABLED` | `database: false` 与 `authDatabase()` 冲突 | 移除 `database: false` |
| `INVALID_ORIGIN` | Origin 不匹配 baseURL / trustedOrigins | 修正线上 origin 或显式登记 trustedOrigins |
| `AUTH_GITHUB_TOKEN_INVALID` | GitHub token 无效或缺失 | 检查 OAuth 凭证与 scope |
| `AUTH_GITHUB_ORG_ACCESS_DENIED` | GitHub 组织访问被拒 | 检查 classic token 的 `read:org` scope 与组织 OAuth 限制 |
| `AUTH_GITHUB_NOT_ORG_MEMBER` | 非目标组织活跃成员 | 检查邀请是否仍 pending |

## 支持宿主

Node、Docker、Cloudflare、Vercel、Netlify、Deno 均可部署；具体差异见官方 `docs/auth/hosts` 页面。
