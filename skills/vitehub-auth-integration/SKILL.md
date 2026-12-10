---
name: vitehub-auth-integration
display_name: "ViteHub Auth集成"
description: 为 Vite/Vue/Nuxt 项目接入 ViteHub Auth（Better Auth）：defineAuth 定义、hubAuth 挂载 /api/auth/**、邮箱密码与社交登录、withAuth 路由守卫、useUserSession 会话钩子；当用户要给 ViteHub 全栈项目加登录、注册、会话、鉴权或 Better Auth 集成时使用。使用前须按准备清单核对 Node/pnpm/框架版本、依赖、OAuth 凭证与生产持久化。
version: 1.2.0
---

# ViteHub Auth集成

## 核心原则

- **先核对、再动手**：任何接入前先向用户输出下方【使用前准备清单】，逐项确认；缺项先询问，不猜版本、不编凭证、不擅自决定持久化方案。
- **一个 Auth Definition 是唯一真源**：`server/auth.ts` 定义认证，`/api/auth/**` 由 ViteHub + Better Auth 接管；不自建鉴权后端，不重复挂载路由。
- **静态与运行时严格分离**：`access.routes` / `access.public` / `access.signIn` / `access.afterSignIn` 必须是可静态扫描的字面量；`secret` / `secrets` / `baseURL` 只能由 `defineAuth()` 回调返回，禁止写成顶层静态字段。
- **持久化是上线门槛**：默认内存存储重启即丢；生产构建会报 `AUTH_C0063`。上线前必须配置 `authDatabase()`、`stateless()` 或从回调返回自定义 Better Auth adapter。
- **数值与清单有时效**：依赖版本、内置 provider 数量、错误码均标注核对日期；不把"截至某日 36 个"说成永久事实，使用前按 references 中的官方链接复核。
- **验收标准是拿到 session，不是拿到 URL**：OAuth 授权码流程的本质是"授权 URL → code → token → userinfo → session"。生成了授权 URL（HTTP 200）只说明第一步成功，**绝不等于登录可用**——用假凭证时 Provider 会在授权页报 `invalid_client` / 404。必须走完整流程拿到 `get-session` 返回的 user 才算通过。
- **无真实凭证时用本地 Mock OAuth**：用户没有 OAuth App 凭证时，不编造占位 client_id 充数；用 `genericOAuth` 指向本地 mock server（`references/mock-oauth.md`），让每个 provider 都能真实走完授权码流程。这是协议允许的完整实现，不是伪造。

## 工作流程

1. **输出准备清单并确认**：按【输出模板】第 1 节给出三档清单（环境 / 按登录方式 / 仅上线前）。用户未确认前置项时停止，不进入编码。清单内容逐字取自【使用前准备清单】，不得删减条件。
2. **判定接入参数**：确认 `host`、`auth_mode`、`stage` 三个必填项；再按场景取 `provider`、`persistence` 等可选项。必填缺失先询问并列出枚举值，可选不传即 `null`。
3. **按场景读取参考**：社交登录读 `references/providers.md` 选 provider 并核对回调地址；**无真实 OAuth 凭证时读 `references/mock-oauth.md`，走本地 Mock 方案**；定义与挂载、路由守卫、客户端钩子读 `references/auth-definition.md`；上线与排错读 `references/production.md`。只读取本场景需要的文档。
4. **安装依赖并落文件**：按场景给确切安装命令；写 `server/auth.ts`，按 `host` 选择 preset 或 `hubAuth()` 挂载；按需要补 `withAuth()` 处理器与 `useUserSession()` 组件。
5. **本地验证（按验收标准执行）**：邮箱密码走 `sign-up/email` → `get-session`；社交登录必须走完整授权码流程（sign-in/social 拿 URL → authorize 同意拿 code → callback 换 session → `get-session` 读到 user）。**禁止只验证到"生成了授权 URL"就宣布通过**；假凭证会在此处暴露。可复用例见 `references/mock-oauth.md` 的端到端测试脚本。
6. **生产化配置**：设置服务端密钥（≥32 字符）、切换持久化、登记 OAuth 回调 origin、核对 Origin 检查与代理设置；按 `references/production.md` 的错误码表自查。
7. **交付与提示**：严格按【输出模板】组装，并输出【强制提示】中命中的全部条目；不追加与认证无关的发散建议。

### 使用前准备清单（步骤 1 必须原样输出）

**A. 环境门槛（不满足就停下，不要开始接入）**

| 项 | 要求 | 自查命令 / 位置 |
|---|---|---|
| Node.js | ≥ 24.15；Nuxt 用 24.x 的 24.15+ 或 26+，**不要 25** | `node -v` |
| 包管理器 | pnpm（文档示例统一用 pnpm；npm / yarn / bun 可替换同名命令） | `pnpm -v` |
| 框架 | Vite 8；或 Nuxt 4.7+ 且带 `nitro` 包；或 Nitro 直连 | `package.json` |
| 可运行应用 | 已按官方 Installation 建好应用并跑通 `GET /api/health`，在应用根目录执行命令 | `curl http://localhost:3000/api/health` |
| 客户端框架 | 需要 `useUserSession()` 时必须把 `vue` 作为**项目直接依赖**安装 | `pnpm add vue` |

**B. 按登录方式准备（选一种或都选）**

| 登录方式 | 需要准备 | 不需要准备 |
|---|---|---|
| 邮箱密码（本地验证） | 一个测试邮箱与 ≥8 位密码 | 账号、API key、OAuth 应用、数据库 |
| 社交登录 | 目标平台的 OAuth App，拿到 `clientId` / `clientSecret`；回调地址填 `{origin}/api/auth/callback/{provider}`，本地即 `http://localhost:3000/api/auth/callback/github`；凭证只放服务端环境变量 | 前端代码里不要出现任何 clientSecret |

**C. 仅上线前需要（本地 PoC 可跳过）**

| 项 | 要求 |
|---|---|
| 会话密钥 | `VITEHUB_SECRET`，或 `BETTER_AUTH_SECRET` / `BETTER_AUTH_SECRETS` / `AUTH_SECRET` 之一；根密钥 **≥ 32 字符**，否则报 `AUTH_R0016` |
| 持久化 | `authDatabase()`（需 `@vite-hub/database` 与 `drizzle-kit@1.0.0-rc.6`，并执行 generate / migrate）；纯社交登录可改用 `stateless()`；或从回调返回自定义 Better Auth adapter |
| 回调域名 | 线上 origin；`baseURL` **只填 origin，不带 path**；子路径部署时回调随之前移，如 `/app/api/auth/callback/github` |
| 反向代理 | 只在**自己控制的**代理会设置 `Host` / `X-Forwarded-*` 时，才开 `trustProxy` 或 `trustedProxyHeaders` |

## 输入参数

| 参数 | 类型 | 必填 | 取值 / 说明 |
|---|---|---|---|
| `host` | 枚举 | 是 | `vite`（Vite 8 + Nitro）、`nuxt`（Nuxt 4.7+ 带 nitro）、`nitro`（直连） |
| `auth_mode` | 枚举 | 是 | `email`（邮箱密码）、`social`（社交登录）、`both`（两者都要） |
| `stage` | 枚举 | 是 | `local-poc`（本地验证，内存存储）、`production`（必须持久化 + 密钥） |
| `provider` | 枚举 | 否 | 内置 provider id，如 `github`（缺省）、`google`、`apple`；完整 36 项见 `references/providers.md`；不在内置清单时用 `generic-oauth`；`auth_mode=email` 时为 `null` |
| `persistence` | 枚举 | 否 | `memory`（仅 `local-poc`）、`auth-database`、`stateless`（仅纯社交）、`custom-adapter`；缺省按 `stage` 与 `auth_mode` 推导 |
| `need_route_guard` | 布尔 | 否 | 是否需要 `withAuth()` / `access.routes` 守卫，缺省 `true` |
| `need_client_hook` | 布尔 | 否 | 是否需要 `useUserSession()` 客户端会话，缺省 `true` |

必填项缺失先询问并列出枚举；可选参数不传即 `null`，不传空字符串；布尔只用 `true` / `false`。

## 边界约束

- **生产禁止内存存储**：`stage=production` 时 `persistence=memory` 或未配置一律拒绝，报出 `AUTH_C0063`；先让用户选定持久化方案再继续。
- **不要使用 `preset` 选项**：`preset` 不是 ViteHub 选项，会报 `VITE_HUB_UNKNOWN_OPTION`；host 用 `host: 'node' | 'cloudflare' | ...`。存在 `server/auth.ts` 即自动开启 Auth，不必写 `auth: true`。
- **集成与 hubAuth 二选一**：完整 ViteHub 应用用 `vitehub()`，独立 `@vite-hub/auth` 用法才手写 `hubAuth()`；不要同时挂载，避免重复接管 `/api/auth/**`。
- **runtime 字段不得静态化**：`baseURL` / `secret` / `secrets` 写成顶层静态字段时拒绝执行，改为 `defineAuth(({ env, requestOrigin }) => ({ ... }))` 回调返回。
- **静态字段禁止回调分支**：`access.routes` / `access.public` / `access.signIn` / `access.afterSignIn` 必须是静态字面量；回调里按条件切换目标时拒绝执行。
- **stateless 有前提**：仅当用户只用社交登录、且所有实例使用同一 `secret` 时可用；启用后不得同时声明 `database` / `secondaryStorage` / `emailAndPassword.enabled` 或存数据类插件。
- **provider 数量标注时效**：引用"36 个内置 provider"时必须附"截至 2026-12-10，以官方源码为准"；不写成 ViteHub 官方承诺的数量。
- **不编造凭证与授权**：不生成真实 OAuth 密钥、不声明某 provider 已授权或可商用、不虚构回调已注册成功；只给配置方法与自查步骤。
- **超范围明确劝退**：非 ViteHub 项目、自建 OAuth 服务器、Auth.js / NextAuth 迁移需求不在本技能范围；说明边界并建议对应方案，不硬套。
- **密钥不落代码库**：示例一律用环境变量占位符；禁止把 `clientSecret` / `BETTER_AUTH_SECRET` 写进 `server/auth.ts` 提交。

## 输出模板

1. **使用前准备清单**：按【工作流程】步骤 1 的三档表格原样输出，并在末尾写"请确认以上项已就绪，我再继续"。
2. **方案结论**：一句话给出 `host` + `auth_mode` + `stage` + `persistence` 的组合与理由，并点明被排除的路径。
3. **落地步骤**：安装命令（按包管理器给一条确切命令）→ 文件清单（`server/auth.ts`、`vite.config.ts` / `nuxt.config.ts`、守卫与组件）→ 每步可直接粘贴的关键代码片段。
4. **本地验证**：给出注册与 `get-session` 的 curl 命令、预期状态码、cookie 名与返回字段；标注"内存存储重启即失效"。
5. **上线检查项**：逐条勾选——密钥 ≥32 字符、持久化已迁移、provider 回调地址与线上 origin 一致、`baseURL` 只含 origin、Origin 检查未被无故关闭、代理 header 仅在自有代理下开启。

## 强制提示（必须随输出给出，不可省略）

**内部约束**（始终遵守，默认不写进正文）：

- 不承诺"绝对安全"或某 provider 一定可用；不编造版本、provider 数量、授权状态与费用。
- 引用官方数据须注明来源与核对日期；`references/` 中与文档冲突时以官方文档为准。
- 不替用户决定是否开启代理信任或关闭 Origin 检查，只给风险说明与自查方法。

**输出提示**（命中任一条件时，必须按【输出模板】附在末尾）：

- `stage=production` 且 `persistence=memory` → 附"内存存储会在服务重启后丢失全部用户与会话，生产构建将报 `AUTH_C0063`，必须先配置持久化"。
- `auth_mode=social` → 附"OAuth 应用的回调地址必须与线上 origin 完全一致；clientSecret 只能放服务端环境变量，切勿提交到代码库"。
- 配置会话密钥 → 附"根密钥长度至少 32 字符，轮换 `VITEHUB_SECRET` 会让全部已登录会话失效"。
- 部署在反向代理后 → 附"仅当你控制的代理设置这些 header 时才开启 `trustProxy` 或 `trustedProxyHeaders`；否则客户端可伪造回调 URL 与邮件链接的 origin"。
- 引用 provider 清单 → 附"内置 provider 截至 2026-12-10 为 36 个，使用前请按 `references/providers.md` 中的官方源码链接复核"。
