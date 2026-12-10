# Auth Definition 与挂载方式

> 核对日期：2026-12-10。来源：https://vitehub.dev/docs/auth 、 https://vitehub.dev/docs/auth/server-api

## 两种挂载方式（二选一，不可同时用）

**方式一：ViteHub 集成（完整 ViteHub 应用）**

只要存在 `server/auth.ts`，Auth 就自动开启；`vite.config.ts` 只需注册 `vitehub()`，不必写 `auth: true`，**也不能写 `preset`**（`preset` 不是 ViteHub 选项，会报 `VITE_HUB_UNKNOWN_OPTION`；切换 host 用 `host: 'node' | 'cloudflare' | ...`）：

```ts
import { defineConfig } from 'vite'
import { vitehub } from 'vite-hub'

export default defineConfig({
  plugins: [vitehub()],
})
```

`auth: true` 也是有效的显式写法；`auth: false` 用于关闭集成。Nuxt 用 `modules: ['vite-hub/nuxt']` + `vitehub: {}`，Auth 走同一套 Definition。

其他 Auth 选项（`basePath`、`route`、`access`、`database`、`secondaryStorage`）全部在 `defineAuth()` 中设置，不要写进 `vitehub()`。

**方式二：独立 `@vite-hub/auth` 包（聚焦 Vite 集成 / 手动 host）**

`vite.config.ts` 手写插件，`hubAuth()` 发现 `server/auth.ts` 并接管 `/api/auth/**`：

```ts
import { defineConfig } from 'vite'
import { hubAuth } from '@vite-hub/auth/vite'

export default defineConfig({ plugins: [hubAuth()] })
```

`defineAuth({ route: false })` 只适用于 host 自行挂载 `#vitehub/auth/server` 处理器的场景；普通项目不要设置。

## 最小 Definition（本地验证）

创建 `server/auth.ts`：

```ts
import { defineAuth } from 'vite-hub/auth'

export default defineAuth({
  appName: 'Acme',
  emailAndPassword: { enabled: true },
})
```

这个文件本身就会开启 Auth；不需要在 `vitehub()` 里再加 `auth` 选项。Better Auth 接管全部 `/api/auth/**` 请求。

## 需要运行时值时改用回调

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

- 回调输入：`env`（注册 Env 集成时的 typed server env）、`requestOrigin`、`request`。
- 回调返回全部选项，不与其它对象合并；每个嵌套对象（如 `advanced`）要在一个地方写全。
- `baseURL` / `secret` / `secrets` 只能出现在回调里。
- 每次请求会重新执行回调；不依赖请求的函数 / adapter 请在回调外创建，避免每次生成新实例。

## 路由守卫

**服务端处理器**：用 `withAuth()` 包装，未登录不进入处理逻辑。

```ts
import { defineEventHandler } from 'vite-hub/server'
import { withAuth } from 'vite-hub/auth/server'

export default defineEventHandler(
  withAuth((_event, { user }) => ({ id: user.id, email: user.email })),
)
```

**统一路由策略**：`defineAuth({ access: { routes: ['/api/admin/**'] } })`。支持 `{ method, route }` 对象；`authorize` 回调在认证通过后运行，返回 `true` 放行、`false` 给 403、`Response` 自定义结果。

**Nuxt 页面**：`definePageMeta({ auth: 'user' })`，无会话访客跳转登录页；`guest` 页面会把已登录用户送到 `access.afterSignIn`。

**静态约束**：`access.routes` / `access.public` / `access.signIn` / `access.afterSignIn` / `access.pages` 必须是静态字面量，Vite 集成据此注册 Nitro 中间件与页面守卫。

## 客户端会话

```ts
import { useUserSession } from 'vite-hub/auth/vue'

const { loggedIn, user, signOut } = useUserSession()
```

返回值：`user`、`session`、`loggedIn`、`pending`、`ready`、`signOut()`、`refresh()` 与 Better Auth `client`（含已配置 client plugins 的端点）。

- 返回值含 `signIn`（Better Auth client 的 `signIn`，用于 `signIn.email(...)`、`signIn.social({ provider, callbackURL })`）、`signOut()`、`refresh()`、`user`、`session`、`loggedIn`、`pending`、`ready` 与 `client`。
- 所有组件共享同一个会话状态；100 个组件调用也只建立一个 Better Auth 订阅。
- `signOut()` 立即在所有组件把 `user` / `session` 置空，可传 `redirectTo`。
- `refresh()` 并发调用共享一次读取；`ready` 首次读取完成后保持 `true`。
- Nuxt 中 composable 从服务端已读取的 session 开始，仅在可能变化时（tab 重新可见、其它 tab 登出）重新读取。
- 类型来自 Auth Definition：`additionalFields` 与 `admin()` 插件字段会自动进入 `useUserSession()`，生成在 `.vitehub/types/auth.d.ts`。

## 前端依赖

`vite-hub/auth/vue` 的导出路径存在，但 `vue` 必须作为项目直接依赖显式安装，否则 `src/main.ts` 会报 `Failed to resolve import "vue"`：

```bash
pnpm add vue
```

## 本地验证（内存存储即可）

```bash
pnpm dev
curl -i -c cookies.txt -X POST http://localhost:3000/api/auth/sign-up/email \
  -H 'content-type: application/json' \
  -d '{"name":"Ada Lovelace","email":"ada@example.com","password":"correct-horse-battery-staple"}'
curl -i -b cookies.txt http://localhost:3000/api/auth/get-session
```

预期：注册返回 `200`、含 `better-auth.session_token` cookie 与新建 user；`get-session` 返回 user 与 session。不带 cookie 或重启服务后返回 `null`——这是内存存储的正常表现。
