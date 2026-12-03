# 交互实现、内容组织与 CMS 接入

> 由 SKILL.md 第 4 步按需加载。目标：用最小脚本解决真实交互，用所有权决定内容归属。

## 一、微交互的三种实现（按优先级）

业务官网的 Tab 切换、下拉菜单、移动端汉堡菜单、轮播，一律从下面三种里选，禁止引入 React/Vue。

1. **纯 CSS `:checked`**（零 JS，最优先）：Tab 用隐藏 radio + label + 兄弟选择器控制显隐。适合 2～5 个静态面板、无状态记忆需求。
2. **原生 JavaScript**（默认推荐）：十几行代码切换 `hidden` / `aria-selected`。技能模板 `src/components/Tabs.astro` 已提供可直接用的实现，带 ARIA 属性。
3. **Alpine.js**（约 15KB）：当交互点 ≥ 4 且需要少量状态时使用，用 `x-data` / `x-show` 写在 HTML 标签上，不用构建步骤、不引入虚拟 DOM。

**选择规则**：交互点 ≤ 3 → 原生 JS（或纯 CSS）；交互点 ≥ 4 且状态增多 → Alpine.js；任何情况下都不为这些交互装 SPA 框架。

## 二、内容归属划分

| 内容类型 | 归属 | 判断标准 |
| :--- | :--- | :--- |
| 首页、服务页、关于我们、法律条款 | 仓库 Markdown/MDX | 开发者或技术营销编辑，变更以周/月计，用 Git + 代码审查控质量 |
| 博客、案例库、新闻、活动页 | 无头 CMS | 市场/销售/内容团队每日编辑，需要预览、权限与协作发布 |

两种来源可在同一个 Astro 项目中并存，用 Content Collections 统一加载。

## 三、仓库内容（默认形态）

用 `src/content/` 按集合组织 Markdown/MDX，在 `src/content.config.ts` 定义 Schema：

```ts
import { defineCollection, z } from 'astro:content';
import { glob } from 'astro/loaders';

const news = defineCollection({
  loader: glob({ pattern: '**/*.md', base: './src/content/news' }),
  schema: z.object({
    title: z.string(),
    pubDate: z.coerce.date(),
    summary: z.string().optional(),
  }),
});

export const collections = { news };
```

**收益**：构建时类型安全（缺字段直接构建失败，问题在发布前暴露）；模板与内容来源解耦，未来切换 CMS 不必重写前端。

## 四、接入无头 CMS（仅当确认需要）

触发条件：`content_source=headless-cms` 或 `hybrid`，且已确认非技术同事需要自助编辑。

两条集成路径：

- **专用集成**：部分 CMS（如 Storyblok）提供官方 Astro 集成，安装后即可在配置中启用，支持组件级可视化编辑。
- **SDK / API 直连**：大多数 CMS 提供 JS SDK 或 REST/GraphQL API。通用做法：在 `.env` 配置 API 密钥 → 建 `src/lib/cms.ts` 初始化客户端 → 在页面 frontmatter 调用 `cms.list()` 取数 → 模板照常渲染。渲染逻辑不变，只换内容来源。

**CMS 选型参考**（2026 年视角，费用以官网实时信息为准）：

- **Sanity**：编辑体验出色，适合市场团队驱动的内容站点，有免费额度。
- **Strapi**：开源 API-first，倾向自托管时长期成本更低。
- **Storyblok**：组件级可视化编辑，对 Astro 有专门集成。

**构建触发**：内容发布时通过 CMS Webhook 调用托管平台（Cloudflare Pages / Netlify / Vercel）的构建钩子触发重建。若使用支持实时内容加载的新版本能力，按当前官方文档决定是否省去重建。

## 五、禁止事项

- 不为"将来可能要接 CMS"提前引入 SDK 与环境变量。
- 不把稳定页面（关于我们、法务条款）塞进 CMS 增加编辑负担。
- 不在浏览器端直连 CMS API 暴露写入密钥；只使用只读 token，密钥放 `.env` 且不提交。
