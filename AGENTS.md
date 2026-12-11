# AGENTS.md — 仓库统一规范

本文件是仓库的**唯一规范入口**：既定义 Agent 调用 Skill 的协议，也定义技能开发、校验与提交规则。`CLAUDE.md` 只有一行 `@AGENTS.md`，不再单独维护内容；新增规则一律写在这里。

## 一、技能发现与注册

- 唯一来源：`skills/{skill-id}/`；入口 `SKILL.md`；元数据 `skill.json`。
- `references/` 只是 `SKILL.md` 的附属资料，不得据此推断技能行为。
- 两者冲突时，以 `SKILL.md` 正文为准，`skill.json` 仅作索引与触发匹配。

| skill-id | display_name | 触发场景 | 版本 |
|---|---|---|---|
| `knowledge-video-bgm` | 知识视频配乐 | 知识类 / 科普 / 教程 / 口播短视频的 BGM 选型、配乐风格、曲目推荐、音量与版权问题 | 1.0.0 |
| `global-resource-discovery-wd` | 全球资源检索WD | 9 大类外部优质资源检索（Telegram / Discord / Reddit / GitHub / GitHub每周趋势 / 论文课程 / 电子书影视 / 搜索指令 / AI 智能体真实案例库），逐条给可访问链接与来源，支持每日汇总；按 11 类领域动态词典（references/information-taxonomy.md）编排（领域动态需外部 last30days 技能协作；该技能为 GitHub 上游副本，本地保留供定时任务使用，已在 .gitignore 忽略、不纳入版本管理） | 1.4.0 |
| `vite-vuln-audit` | Vite漏洞审计修复 | 扫描目录下所有 Vue/Vite 项目，按 GHSA-p4f5-76q4-ffq7（CVSS 9.1）判定受影响项目并分级；`reach` 子命令做静态可达性 A/B/C 分级 + 来源归属（企业内网/外部开源/未知）辅助排修复优先级，区分配置层命中与公网可达；用户可指定项目一键升级修复（备份 + 构建验证 + 失败回滚，零依赖） | 1.2.0 |
| `text-humanizer` | 文本去AI味 | 对任意文本去 AI 味：扫描并删除 11 类 AI 套路表达，按行文五律删可替换废话、禁修辞性状语副词、只写给一个人、敢表态，三遍流程改写后只交付最终文本；支持逐段诊断、语气样本校准与多档改写强度 | 1.2.0 |
| `astro-site-builder` | Astro建站 | 为交互较少的业务官网做静态建站：路径决策、最小脚手架、组件化、微交互、内容与表单、静态托管；默认零 JS、不上 CMS，按需引入；含可执行初始化脚本与组件模板 | 1.0.0 |
| `16-opc-startup-steps` | AI电商全链路创业方法论 | 面向一人公司的电商 / 跨境电商四阶段带门禁方法论：消费者洞察 → 产品与品牌 → 阵地与供应链 → 增长，15 个步骤、14 份标准化交付物（T1-T14）；用于品牌起盘、跨境选品、DTC 独立站从零搭建、AI 辅助产品开发 | 1.0.0 |
| `deploy-minicpm-ocr-service` | MiniCPM-OCR部署 | 在新机器（Windows / Linux / WSL / macOS）部署 MiniCPM-OCR 服务（llama.cpp 双后端 + Python 网关 + 浏览器测试台）；覆盖 CPU / GPU / 混合模式选型、GPU 参数坑位、跨网段访问与逐层诊断 | 1.0.1 |
| `vitehub-auth-integration` | ViteHub Auth集成 | 为 Vite/Vue/Nuxt 项目接入 ViteHub Auth（Better Auth）：defineAuth 定义、hubAuth 挂载 `/api/auth/**`、邮箱密码与 36 个内置社交登录、withAuth 守卫与 useUserSession 会话；先输出使用前准备清单（环境 / 登录方式 / 上线项）再执行，含本地 Mock OAuth 无凭证方案、完整授权码流程验收标准、生产持久化与排错 | 1.2.0 |

新增或改名技能后，必须同步更新本表与 `README.md` 的技能索引。

## 二、调用格式

**显式调用**（推荐）：`使用 $knowledge-video-bgm 帮我处理：<需求描述>`

**结构化调用**（Agent 之间传参）：

```json
{
  "skill": "knowledge-video-bgm",
  "input": { "content_type": "history", "duration_seconds": 180, "platform": "douyin" }
}
```

**隐式调用**：用户描述命中 `skill.json.triggers` 或 `SKILL.md.description` 时自动匹配，由 `skill.json.allow_implicit_invocation` 控制，缺省 `true`。

入参约定：

- 优先枚举字符串；枚举取值维护在 `SKILL.md` 的【输入参数】。
- 可选参数不传即 `null`，不传空字符串；布尔只用 `true` / `false`。
- 数值带单位（`duration_seconds: 180`），不写"三分钟"。
- 一次调用一个明确需求；复合需求拆分后按顺序多次调用。

## 三、执行流程（所有技能统一）

1. **匹配**：定位 `skill-id`，确认技能存在。
2. **读取**：完整读 `skills/{skill-id}/SKILL.md`，需要时再读它引用的 `references/`。
3. **校验入参**：必填项与枚举合法性；缺失时先询问用户，不得臆造。
4. **执行**：严格按 `SKILL.md` 的 Step 1 → Step N，不跳步、不合并、不自创分支。
5. **组装**：用内置【输出模板】，保持章节顺序与字段名。
6. **提示**：强制风险 / 版权 / 免责提示必须输出。
7. **收口**：不追加与本技能无关的发散建议（用户主动追问除外）。

## 四、输出规范

- **结构固定**：模板章节不得删减、重排、改名。
- **不编造**：不编造授权状态，不承诺商用安全，不虚构资源可用性。
- **数值固定**：BPM、音量比例、阈值用技能内写死的值，不浮动。
- **冲突处理**：输入矛盾时走【边界约束】明确取舍，不自由发挥。
- **语言**：跟随用户当前语言，技能内置术语保留原文。

## 五、禁止行为

运行期：

- ❌ 修改 `SKILL.md` / `skill.json` / `references/`（只读使用，改动走开发流程）
- ❌ 跨技能挪用内部规则，或跳过【边界约束】与强制提示
- ❌ 参数缺失、越界时"猜一个值"继续执行
- ❌ 把技能规则原文当答案贴给用户，而不输出组装结果

开发期：

- ❌ 硬编码具体商业曲目名并宣称可商用；编造授权状态或平台政策
- ❌ 提交临时文件、日志、构建产物
- ❌ 新增与本源规范冲突的第二份"总纲"文档

## 六、异常处理

| 情况 | 处理方式 |
|---|---|
| 必填参数缺失 | 询问缺失字段，并列出可选枚举值 |
| 参数不在枚举内 | 提示可选范围让用户重选，不映射到最接近项 |
| 需求超出技能边界 | 说明能力范围；可推荐更合适技能，但不硬答 |
| 技能不存在 | 列出仓库实际存在的 `skill-id`，不虚构 |
| 仓库与已装载副本版本冲突 | 以仓库为准，提示重新同步技能目录 |
| `references/` 文件缺失 | 报出缺失文件名并停止依赖该文件的步骤 |

## 七、技能开发规范

环境：Windows + PowerShell 7（脚本兼容 5.1）；文本统一 UTF-8 + LF，由 `.gitattributes` 保证。

### 7.1 目录与命名

```
skills/{skill-id}/
├── SKILL.md          # 必需：目标、流程、参数、模板、约束
├── skill.json        # 必需：id、显示名、触发词、版本
├── CHANGELOG.md      # 版本有变更时必需：逐版本变更记录（新建技能可暂缺）
├── references/*.md   # 可选：长资料、词库、对照表
└── agents/*.yaml     # 可选：各运行时适配
```

- `skill-id`：小写字母 / 数字 / 短横线，2～40 字符。
- `SKILL.md` frontmatter `name` = 目录名 = `skill.json.id`，三处逐字一致。
- `display_name` 在 `SKILL.md` / `skill.json` / `agents/*.yaml` 中必须一致。
- `display_name`：以中文可读名为主，允许嵌入产品 / 技术英文专名（如 `Astro`、`Vite`、`MiniCPM-OCR`）；长度 2～20 字，以准确表意为先，不为凑字数缩写。
- `references/` 只放被 `SKILL.md` 真正引用的文件，不留悬空引用；技能目录内不放二进制与临时文件。

### 7.2 SKILL.md

frontmatter 必填 `name` / `display_name` / `description`；`description` 要写清"做什么 + 什么时候用"，并含触发关键词。

正文固定顺序：**核心原则 → 工作流程 → 输入参数 → 边界约束 → 输出模板 → 强制提示**，缺章节需说明原因。

写法：祈使句；数值写死并给区间；每条规则可判定"做到 / 没做到"；不写营销话术。

### 7.3 skill.json

必填 `id` / `display_name` / `description` / `version`；`description` 与 frontmatter 一致；`references` 路径必须存在；改动同步 `version` 与 `updated`。

```json
{
  "id": "demo-skill",
  "display_name": "演示技能",
  "description": "做什么 + 什么时候用",
  "version": "1.0.0",
  "tags": [],
  "triggers": [],
  "entry": "SKILL.md",
  "references": [],
  "allow_implicit_invocation": true,
  "language": "zh-CN",
  "updated": "2026-11-17"
}
```

### 7.4 新增技能

```powershell
pwsh -File .\scripts\new-skill.ps1 -Id my-skill -DisplayName "我的技能" -Description "何时使用"
```

1. 生成骨架 → 2. 写 `SKILL.md` 核心原则与工作流程 → 3. 长资料下沉到 `references/` → 4. 填 `skill.json` → 5. 需要时补 `agents/` 适配 → 6. 更新本文件注册表与 README 索引 → 7. 跑校验。

新建技能 `CHANGELOG.md` 可缺省（首版即 1.0.0）；从第二个版本起必须建立并逐次追加。

### 7.5 校验与提交

```powershell
pwsh -File .\scripts\validate-skills.ps1
```

必须全绿再提交。提交信息用 `feat(skill): add <id>` / `fix(skill): <id> ...` / `docs: ...` / `chore: ...`；一次提交一件事，新增技能与规范修改分开提交。

## 八、版本与变更

- 语义变更（流程、参数、输出结构）→ 升 `minor` 或 `major`；文字修订与参考文档补充 → 升 `patch`。
- 每次变更同步 `skill.json.version`、`skill.json.updated`、`README.md` 技能索引。
- **每次版本变更必须在 `skills/{skill-id}/CHANGELOG.md` 顶部新增一条记录**（新建技能允许首版暂无该文件）。格式参照 `skills/text-humanizer/CHANGELOG.md`：标题 `# <skill-id> 变更记录`，每版本 `## x.y.z — YYYY-MM-DD`，正文含「为什么改 / 新增 / 变更 / 边界 / 发布」小节（无对应内容的小节可省略，但「为什么改」与「发布」保留）。
- `CHANGELOG.md` 只允许追加，不回写历史版本条目；记录中的版本号须与 `skill.json.version` 一致，校验脚本会检查当前版本是否已登记。
- 只改索引、规范等仓库级文件不涉及技能版本时，无需改技能的 `CHANGELOG.md`。
