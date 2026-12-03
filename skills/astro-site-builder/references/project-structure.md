# 最小项目结构与组件化

> 由 SKILL.md 第 3 步按需加载。目标：用最少依赖搭出可维护的静态官网骨架。

## 一、一键初始化

技能自带脚手架脚本 `scripts/init-site.mjs`（跨平台，需 Node.js 18+）：

```bash
node <skill-dir>/scripts/init-site.mjs ./my-site
cd ./my-site
npm run dev      # 本地开发
npm run build    # 产物在 dist/
```

脚本生成最小文件树，不调用 `create-astro` 交互式向导，不写入与建站无关的依赖。若目标目录已存在文件，脚本会拒绝覆盖（加 `--force` 才覆盖）。

## 二、生成后的目录结构

```
my-site/
├── package.json              # 仅 astro / tailwindcss / @tailwindcss/vite
├── astro.config.mjs          # 注册 Tailwind Vite 插件
├── tsconfig.json             # 继承 astro/tsconfigs/strict
├── src/
│   ├── env.d.ts
│   ├── styles/global.css     # @import "tailwindcss"
│   ├── layouts/BaseLayout.astro   # 统一 head / SEO / 页头页脚
│   ├── components/Card.astro      # 卡片复用模板
│   ├── components/Tabs.astro      # 原生 JS Tab 模板
│   ├── components/ContactForm.astro  # 第三方表单模板
│   └── pages/index.astro     # 首页示例
└── README.md
```

## 三、关键配置要点

- `package.json`：`"type": "module"`，scripts 只有 `dev` / `build` / `preview` / `check`。依赖由脚手架通过 `npm install` 写入具体版本，不在模板中写死版本号。
- `astro.config.mjs`：只注册 Tailwind Vite 插件，不配置 `site` 以外的集成，不开 `output: 'server'`。
- `global.css`：Tailwind 4 用 `@import "tailwindcss";`，不引入额外 UI 框架样式。
- `BaseLayout.astro`：用 `Astro.props` 接收 `title`、`description`，统一输出 title / meta description / OG 标签。

## 四、组件化：用参数代替复制粘贴

把九宫格、三列卡片、服务列表都收敛到 `Card.astro`，页面只传数据：

```astro
---
import Card from '../components/Card.astro';
const services = [
  { title: '跨境电商', desc: '...', icon: '/icons/cross-border.svg' },
  { title: '服务贸易', desc: '...', icon: '/icons/trade.svg' },
];
---
<div class="grid grid-cols-1 gap-4 md:grid-cols-3">
  {services.map((item) => <Card {...item} />)}
</div>
```

组件定义接收 `title` / `desc` / `icon` 等 props，用 `interface Props` 声明类型。样式用 Tailwind 工具类直接写在标签上，响应式加 `md:` 前缀，不维护一堆自定义 class 名。

## 五、禁止事项

- 不安装 `@astrojs/react`、`@astrojs/vue`、`@astrojs/svelte` 等 UI 框架集成（除非用户明确要求且交互确实复杂）。
- 不开 SSR、不写 `src/pages/api/*`、不引入数据库客户端。
- 不为了"布局好看"引入组件库：业务官网的布局用 Tailwind 十余行工具类即可解决。
- 不复制粘贴重复的 HTML 片段：出现第二次就抽成 `.astro` 组件。
