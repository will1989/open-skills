# 表单、静态托管与验收清单

> 由 SKILL.md 第 5 步按需加载。目标：不自写后端，把站点交付到可访问的静态托管。

## 一、表单提交（不自写后端）

按 `form_backend` 选择，把 `<form>` 直接指向第三方服务：

| 服务 | 做法 | 适合 |
| :--- | :--- | :--- |
| **Formspree** | `<form action="https://formspree.io/f/<your-id>" method="POST">` | 通用、接入最快 |
| **Netlify Forms** | 表单加 `data-netlify="true"`，部署到 Netlify 后自动生效 | 已用 Netlify 托管 |
| **Getform** | 同样用 `action` 指向端点 | 需要自定义收件配置 |
| **custom** | 用户自有接口；本技能只生成表单结构，不实现服务端 | 已有内部系统 |

模板 `src/components/ContactForm.astro` 已包含姓名、邮箱、公司、需求描述字段与基础校验。所有模板中的端点均为占位符，交付时必须提示用户替换成自己的端点，不得编造真实 ID。

## 二、静态托管部署

| 平台 | 构建命令 | 输出目录 | 说明 |
| :--- | :--- | :--- | :--- |
| Cloudflare Pages | `npm run build` | `dist` | 静态资源请求免费，适合默认选择 |
| Netlify | `npm run build` | `dist` | 与 Netlify Forms 配合最顺 |
| GitHub Pages | `npm run build` | `dist` | 需配置 base 路径 |
| Vercel | `npm run build` | `dist` | 静态导出，无需 Serverless |

**通用流程**：代码推到 Git 仓库 → 托管平台连接仓库 → 填构建命令与输出目录 → 自动构建发布 → 配自定义域名与 HTTPS。

**CMS Webhook**：内容发布时由 CMS 调托管平台构建钩子触发重建；首次接入时在平台侧复制 Build Hook URL 填入 CMS Webhook 配置。

## 三、验收清单（逐项核对）

- [ ] `npm run build` 通过，`dist/` 只有 HTML/CSS/图片与极少量 JS
- [ ] `dist/` 中无 React/Vue 等框架运行时产物；无交互页面的 HTML 不含 `<script>` 引用
- [ ] 所有页面有独立 `title` 与 `meta description`，OG 标签齐全
- [ ] 有 sitemap 与 robots.txt（需要 SEO 时）
- [ ] 表单提交端到端可用，收件方收到测试邮件/通知
- [ ] 移动端断点正常（Tailwind `md:` 生效）
- [ ] Tab / 菜单带 ARIA 属性，键盘可操作
- [ ] 图片有 `alt`，标题层级 h1→h2→h3 无跳跃
- [ ] 无 `.env` 或密钥文件被提交到仓库
- [ ] 托管预览链接可访问，HTTPS 正常

## 四、交付时必须说明的边界

- 表单数据经第三方服务转发，需按实际业务配置隐私政策与数据保留策略。
- 静态站点不是"零维护"：域名续费、证书、依赖更新、表单端点有效性仍需定期检查。
- 不承诺 Lighthouse 分数或绝对安全；给出验收方法而非数值保证。
