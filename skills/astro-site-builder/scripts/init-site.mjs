#!/usr/bin/env node
import { mkdirSync, writeFileSync, existsSync, readdirSync, copyFileSync } from 'node:fs';
import { join, dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { execFileSync } from 'node:child_process';

const here = dirname(fileURLToPath(import.meta.url));
const skillRoot = resolve(here, '..');
const args = process.argv.slice(2);
const force = args.includes('--force');
const skipInstall = args.includes('--no-install');
const targetArg = args.find((a) => !a.startsWith('--'));

if (!targetArg) {
  console.error('用法: node init-site.mjs <目标目录> [--force] [--no-install]');
  process.exit(1);
}

const target = resolve(process.cwd(), targetArg);
if (existsSync(target) && readdirSync(target).length > 0 && !force) {
  console.error(`目标目录非空：${target}\n如需覆盖请加 --force`);
  process.exit(1);
}

const files = {
  'package.json': `{
  "name": "astro-business-site",
  "private": true,
  "type": "module",
  "scripts": {
    "dev": "astro dev",
    "build": "astro build",
    "preview": "astro preview"
  }
}
`,
  'astro.config.mjs': `import { defineConfig } from 'astro/config';
import tailwindcss from '@tailwindcss/vite';

export default defineConfig({
  vite: {
    plugins: [tailwindcss()],
  },
});
`,
  'tsconfig.json': `{
  "extends": "astro/tsconfigs/strict",
  "include": [".astro/types.d.ts", "**/*"],
  "exclude": ["dist"]
}
`,
  'src/env.d.ts': `/// <reference types="astro/client" />
`,
  'src/styles/global.css': `@import "tailwindcss";
`,
  'src/layouts/BaseLayout.astro': `---
import '../styles/global.css';

interface Props {
  title: string;
  description?: string;
}

const { title, description = '公司介绍、服务范围与业务咨询' } = Astro.props;
---

<!doctype html>
<html lang="zh-CN">
  <head>
    <meta charset="UTF-8" />
    <meta name="viewport" content="width=device-width" />
    <title>{title}</title>
    <meta name="description" content={description} />
    <meta property="og:type" content="website" />
    <meta property="og:title" content={title} />
    <meta property="og:description" content={description} />
  </head>
  <body class="min-h-screen bg-white text-slate-800 antialiased">
    <header class="border-b border-slate-200">
      <nav class="mx-auto flex max-w-6xl items-center justify-between px-6 py-4">
        <a href="/" class="text-lg font-medium text-slate-900">公司名称</a>
        <div class="flex gap-6 text-sm">
          <a href="#services" class="hover:text-slate-500">服务</a>
          <a href="#about" class="hover:text-slate-500">关于</a>
          <a href="#contact" class="hover:text-slate-500">咨询</a>
        </div>
      </nav>
    </header>
    <main class="mx-auto max-w-6xl px-6 py-12">
      <slot />
    </main>
    <footer class="border-t border-slate-200 py-8 text-center text-sm text-slate-500">
      © 2026 公司名称 · 待替换为客户真实信息
    </footer>
  </body>
</html>
`,
  'src/pages/index.astro': `---
import BaseLayout from '../layouts/BaseLayout.astro';
import Card from '../components/Card.astro';
import Tabs from '../components/Tabs.astro';
import ContactForm from '../components/ContactForm.astro';

const services = [
  { title: '服务一', desc: '请用真实业务描述替换。', icon: '/icons/service-1.svg' },
  { title: '服务二', desc: '请用真实业务描述替换。', icon: '/icons/service-2.svg' },
  { title: '服务三', desc: '请用真实业务描述替换。', icon: '/icons/service-3.svg' },
];

const tabs = [
  { label: '跨境电商', content: '此处填写跨境电商业务介绍。' },
  { label: '服务贸易', content: '此处填写服务贸易业务介绍。' },
];
---

<BaseLayout title="公司首页" description="请用真实业务描述替换首页简介">
  <section class="py-12">
    <h1 class="text-3xl font-medium text-slate-900">欢迎来到公司官网</h1>
    <p class="mt-4 max-w-2xl leading-7 text-slate-600">这是 Astro 静态站示例首页。所有文案与图标均为占位符，请替换为真实业务信息。</p>
  </section>

  <section id="services" class="py-12">
    <h2 class="text-2xl font-medium text-slate-900">服务范围</h2>
    <div class="mt-6 grid grid-cols-1 gap-4 md:grid-cols-3">
      {services.map((item) => <Card {...item} />)}
    </div>
  </section>

  <section id="industries" class="py-12">
    <h2 class="text-2xl font-medium text-slate-900">行业方案</h2>
    <div class="mt-6"><Tabs tabs={tabs} /></div>
  </section>

  <section id="contact" class="py-12">
    <h2 class="text-2xl font-medium text-slate-900">业务咨询</h2>
    <div class="mt-6 max-w-xl"><ContactForm /></div>
  </section>
</BaseLayout>
`,
  'README.md': `# 静态业务官网

由 astro-site-builder 技能生成的最小 Astro 站点。

## 命令

- npm run dev — 本地开发
- npm run build — 构建到 dist/
- npm run preview — 预览构建产物

## 交付前必做

1. 替换所有占位文案、图标与链接。
2. 把 ContactForm.astro 中的表单端点换成自己的 Formspree / Getform 地址。
3. 按验收清单核对：产物无框架 JS、SEO 元信息、表单可用、移动端适配、可访问性。
4. 部署到静态托管（Cloudflare Pages / Netlify / GitHub Pages），构建命令 npm run build，输出目录 dist。
`,
};

mkdirSync(target, { recursive: true });
for (const [rel, content] of Object.entries(files)) {
  const filePath = join(target, rel);
  mkdirSync(dirname(filePath), { recursive: true });
  writeFileSync(filePath, content, 'utf8');
}

const componentsDir = join(target, 'src', 'components');
mkdirSync(componentsDir, { recursive: true });
for (const name of ['Card.astro', 'Tabs.astro', 'ContactForm.astro']) {
  copyFileSync(join(skillRoot, 'assets', name), join(componentsDir, name));
}

console.log(`已生成最小 Astro 站点：${target}`);

if (skipInstall) {
  console.log('已跳过依赖安装，请手动运行 npm install。');
} else {
  const npm = process.platform === 'win32' ? 'npm.cmd' : 'npm';
  console.log('正在安装 astro / tailwindcss / @tailwindcss/vite ...');
  execFileSync(npm, ['install', 'astro', 'tailwindcss', '@tailwindcss/vite'], {
    cwd: target,
    stdio: 'inherit',
  });
  console.log('完成。运行 npm run dev 启动开发服务器。');
}
