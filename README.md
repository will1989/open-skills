# OpenSkills

自研通用 Agent Skills 仓库。所有技能以独立子文件夹管理，每个 Skill 自包含、可单独分发、可被各类 Agent（豆包 / Claude Code / Codex / 其他支持 SKILL.md 的运行时）直接读取执行。

## 设计目标

1. **自包含**：一个技能目录拿走即可用，不依赖仓库其他部分。
2. **可机读**：`SKILL.md` 的 frontmatter + `skill.json` 双份元数据，人类与程序都能解析。
3. **可校验**：统一的命名、字段、目录结构规范，配套 `scripts/` 下的脚手架与校验脚本。
4. **可复用**：技能内部逻辑闭环，不跨技能挪用规则；公共约定写在根目录规范里。

## 目录结构

```
OpenSkills/
├── README.md                     # 仓库总览（本文件）
├── AGENTS.md                     # 唯一规范：调用协议 + 开发/校验/提交规则
├── CLAUDE.md                     # 仅一行 @AGENTS.md，指向统一规范
├── skills/
│   └── {skill-id}/               # 技能 ID，小写短横线命名
│       ├── SKILL.md              # 【强制】技能主定义：目标、流程、参数、模板、约束
│       ├── skill.json            # 【强制】技能元数据：id、名称、标签、触发描述、版本
│       ├── CHANGELOG.md          # 版本有变更时必需：逐版本变更记录（新建技能可暂缺）
│       ├── references/           # 可选：附属参考文档、词库、对照表
│       │   └── *.md
│       └── agents/               # 可选：各运行时适配配置
│           ├── doubao.yaml
│           └── openai.yaml
└── scripts/
    ├── new-skill.ps1             # 一键生成技能目录树 + 骨架文件
    └── validate-skills.ps1       # 校验全部技能的结构与元数据一致性
```

## 命名规范

| 对象 | 规则 | 示例 |
|---|---|---|
| 技能目录 / `skill.json.id` | 小写字母、数字、短横线，2～40 字符 | `knowledge-video-bgm` |
| `SKILL.md` frontmatter `name` | 必须与目录名完全一致 | `knowledge-video-bgm` |
| `display_name` | 以中文可读名为主，可嵌入产品 / 技术英文专名（如 `Astro`、`Vite`、`MiniCPM-OCR`）；2～20 字，以准确表意为先，不为凑字数缩写 | `知识视频配乐`、`Astro建站`、`AI电商全链路创业方法论` |
| 参考文档 | 小写短横线 `.md`，按用途命名 | `genres.md`、`tracks.md` |

## 快速开始

### 新建一个技能

```powershell
pwsh -File .\scripts\new-skill.ps1 -Id my-skill-id -DisplayName "我的技能" -Description "一句话说明什么时候该用这个技能"
```

脚本会创建 `skills/my-skill-id/{SKILL.md, skill.json, references/, agents/}` 并填充骨架，随后按 `AGENTS.md` 第七节的流程补全内容。

### 校验仓库

```powershell
pwsh -File .\scripts\validate-skills.ps1
```

校验项：目录名与 `skill.json.id` 一致、frontmatter `name` 与目录名一致、必填字段齐全、`references/` 内被引用的文件真实存在、`display_name` 在 `SKILL.md` / `skill.json` / `agents/*.yaml` 中保持一致。

## 技能索引

| skill-id | 显示名称 | 用途 | 版本 |
|---|---|---|---|
| `knowledge-video-bgm` | 知识视频配乐 | 知识 / 科普 / 口播讲解类视频的 BGM 风格选型、曲目方向、混音音量与版权核验 | 1.0.0 |
| `global-resource-discovery-wd` | 全球资源检索WD | 9 大类外部优质资源检索与可核验资源清单（含 GitHub 每周趋势、AI 智能体真实案例库），逐条给可访问链接与来源，支持每日速递汇总；含 11 类领域动态信息分类体系（领域动态需外部 last30days 技能协作；该技能为 GitHub 上游副本，本地保留供定时任务使用，已在 .gitignore 忽略、不纳入版本管理） | 1.4.0 |
| `vite-vuln-audit` | Vite漏洞审计修复 | 扫描目录下所有 Vue/Vite 项目，按 GHSA-p4f5-76q4-ffq7（CVSS 9.1 RCE）判定风险并分级；`reach` 子命令做静态可达性 A/B/C 分级 + 来源归属（企业内网/外部开源/未知）辅助排优先级，区分配置层命中与公网可达；用户可指定项目一键修复——备份后仅升级 vite 到官方安全版本，重装依赖、构建验证、失败自动回滚（零第三方依赖） | 1.2.0 |
| `text-humanizer` | 文本去AI味 | 任意文本去 AI 味：扫描并删除 11 类 AI 套路表达，按行文五律删可替换废话、禁修辞性状语副词、只写给一个人、敢表态，三遍改写后只交付最终文本；支持逐段诊断、语气样本校准、多档改写强度与高风险文本提示 | 1.2.0 |
| `astro-site-builder` | Astro建站 | 为交互较少的业务官网做静态建站：路径决策、最小脚手架、组件化、微交互、内容与表单、静态托管；默认零 JS、不上 CMS，按需引入；含可执行初始化脚本与组件模板（MIT） | 1.0.0 |
| `16-opc-startup-steps` | AI电商全链路创业方法论 | 面向一人公司的电商 / 跨境电商四阶段带门禁执行方法论：消费者洞察 → 产品与品牌 → 阵地与供应链 → 增长，共 15 个步骤、14 份标准化交付物（T1-T14）；用于规划或启动电商品牌、跨境选品、从零搭建 DTC 独立站、AI 辅助产品开发 | 1.0.0 |
| `deploy-minicpm-ocr-service` | MiniCPM-OCR部署 | 在 Windows / Linux / WSL / macOS 新机器部署 MiniCPM-OCR 服务（llama.cpp 双后端 + Python 网关 + 浏览器测试台）；含 CPU / GPU / hybrid 模式选型、GPU 参数实测值、跨网段访问与 doctor.sh 逐层诊断 | 1.0.1 |
| `vitehub-auth-integration` | ViteHub Auth集成 | 为 Vite/Vue/Nuxt 项目接入 ViteHub Auth（Better Auth）：defineAuth 定义、hubAuth 挂载 `/api/auth/**`、邮箱密码与社交登录、withAuth 路由守卫与 useUserSession 会话钩子；先输出三档准备清单，附 36 个内置 provider 清单、无真实凭证时的本地 Mock OAuth 完整方案与端到端验收、生产持久化与错误码速查（MIT） | 1.2.0 |

新增技能后请同步更新本表。**每次技能版本变更必须在其 `CHANGELOG.md` 顶部追加一条记录**（写明为什么改 / 新增 / 变更 / 边界 / 发布），新建技能首版可暂无该文件。格式参照 `skills/text-humanizer/CHANGELOG.md`。已有变更记录：[vite-vuln-audit](skills/vite-vuln-audit/CHANGELOG.md)、[text-humanizer](skills/text-humanizer/CHANGELOG.md)。

## 技能装载位置

仓库是**唯一源码**，各运行时从自己的技能根目录加载：

- 豆包（本机）：`C:\Users\wzf\AppData\Local\Doubao\User Data\Default\.doubao\agent_mode\workspace\.user_skills\`
- 通用约定：`~/.agents/skills/`、`~/.claude/skills/`

同步方式：把 `skills/{skill-id}/` 整个目录复制到目标技能根目录即可；不要反向修改仓库外的副本，改动一律回仓库。

## 规范入口

调用协议、输出约束、开发与提交规则只有一份，全部在 [AGENTS.md](AGENTS.md)；`CLAUDE.md` 仅一行 `@AGENTS.md` 引用它，避免两处规范漂移。改规则只改 AGENTS.md。

## License

本仓库以 **MIT License** 开源，详见 [LICENSE](LICENSE)。

单个技能默认沿用仓库的 MIT 许可；若某技能需要不同许可，在该技能 `skill.json` 的 `license` 字段单独声明（当前 `astro-site-builder` 显式标注 `MIT`）。
