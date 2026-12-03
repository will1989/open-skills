# 领域动态信息分类体系（last30days 编排词典）

本文件是「全球资源速递」邮件中【今日领域动态】板块的分类依据。它把 `last30days`（近30天舆情研究）技能能产出的信息，按**信息类型**归纳为 11 类，每类给出：定义、触发信号、引擎命令骨架、主要数据源、产出形态、时效价值、轮换编排建议。

定位：WD 技能回答「去哪找资源」，`last30days` 回答「各领域正在发生什么」。本词典只负责后者在每日速递里的编排，不改变 `last30days` 自身输出契约，也不改变 WD 的 9 类资源清单与【输出模板】。

**核心价值（社交情报 vs 官方渠道）**：这些动态来自真实用户的讨论、投票、GitHub 行为与预测市场赔率（Reddit 赞同票、HN points、Polymarket 概率、GitHub PR），反映的是「公司在做什么、社区怎么想、钱押在哪」，往往早于或不会出现在 LinkedIn、官网新闻稿等官方渠道。这是本板块区别于普通资讯摘要的地方。

---

## 使用前置（不可跳过）

执行任何命令前，按 `last30days` 的 SKILL.md 完成 bootstrap：读 `references/runtime.md` 全文、跑 stale-clone 自检、解析 Python 3.12+ 解释器、用 `--resolve-save-dir` 确认保存目录。本文件里的命令是**骨架**，不是绕过 skill 契约的捷径。

- 引擎路径：`E:/Font-End-Projects/OpenSkills/skills/last30days/scripts/last30days.py`（工作目录 `E:/Font-End-Projects/OpenSkills`）
- save-dir 统一：`E:/WorkBuddyProducts/last30days-data`（避免写 C 盘）
- 本机增强源现状（`--diagnose` 实测 2026-11-19）：可用 `reddit / x / hackernews / polymarket / github / grounding`；`gh` 已装，`yt-dlp` 与各类 `*-pp-cli`（Digg/Techmeme/arxiv）未装
- **X/bird 源本机不稳定**：即使外网可用，X 搜索仍会超时 45s+。全局浅发现（不带领域词）不查 X，稳定 13s；**凡带领域词或做人物/普通主题研究，一律加 `EXCLUDE_SOURCES=x`** 绕开 X，否则单条可能空耗 1 分钟
- 本机无 host WebSearch（`native_search=false`）：普通主题与人物研究用 `--auto-resolve` 让引擎自行发现 subreddit/handle
- 每条动态须保留引擎原始证据（来源平台、points/comments 或 native interactions、velocity/momentum 标签、Polymarket 赔率、follow-up 命令），不虚构；互动数据与榜单均为核验时点快照，标注「以页面当前显示为准」

---

## 分类总表（11 类）

| # | 类型 slug | 中文名 | 回答的问题 | 引擎模式 | 建议轮换日 |
|---|---|---|---|---|---|
| 1 | `trending` | 趋势发现 | 什么正在爆发 | `--discover` 发现模式 | 每日必跑（雷达）+ 周日深挖 |
| 2 | `person` | 关键人物追踪 | 某个人在做什么 | person 模式（实体 targeting） | 周二 |
| 3 | `company` | 企业战略信号 | 某公司在暗中布局什么 | 默认公司运行 + Secret Signals | 周一 |
| 4 | `hiring` | 招聘信号 | 招聘透露了什么方向 | `--hiring-signals` | 周一 |
| 5 | `comparison` | 横向对比 / 选型 | A、B、C 怎么选 | COMPARISON / `--competitors` | 周三 |
| 6 | `breaking` | 突发 / 文娱事件 | 突发事件全貌如何 | 普通主题 + Polymarket | 周五 |
| 7 | `geopolitics` | 地缘宏观 | 世界正在发生什么 | 普通主题 + Polymarket + 财经 | 周五 |
| 8 | `travel` | 旅行 / 地点情报 | 去某地前该知道什么 | 普通主题（地点实体） | 周六 |
| 9 | `learning` | 快速学习 / 提示词 | 社区验证的有效方法是什么 | PROMPTING 输出类型 | 周四 |
| 10 | `recommendations` | 产品推荐 / 选型 | 某类里哪个值得用 | recommendations intent | 周三 |
| 11 | `general` | 通用舆论研究 | 某话题大家怎么看 | 普通主题（兜底） | 周日 / 随时 |

---

## 分类详解

### 1. `trending` 趋势发现
- **定义**：扫描 Reddit r/all、Hacker News front/best、Digg、认证后的 X 等热点源，由智能体评审候选（命名、过滤垃圾、判断内容价值），产出按增长速度排序的话题。
- **触发信号**：`what's exploding`、`trending`、`热点`、`爆发`、`值得关注的新话题`。
- **命令骨架**：
  - 每日雷达（浅发现，13s，稳定）：`python skills/last30days/scripts/last30days.py --discover --discover-shallow --emit=compact --save-dir="E:/WorkBuddyProducts/last30days-data"`
  - 技术视角（37s）：`env EXCLUDE_SOURCES=x python skills/last30days/scripts/last30days.py --discover "AI agents" --discover-shallow --emit=compact --save-dir=...`
  - 深度三步协议（周日，约几分钟）：`--discover --nominate-only` → `--discover --judgments <file>` → `--discover --finalize [--angles <file>]`， judgments/angles 用 heredoc 临时文件；产出 5–10 个话题 + Podcast/X 长文切入角度。
- **主要数据源**：Reddit listing、Hacker News（Algolia）、Digg、X（认证后）。
- **产出形态**：话题名 + momentum 标签 + velocity + 跨平台证据 + follow-up 命令；深度版另含双角度与 pipeline。
- **时效价值**：最高——话题爆发前捕获。守门规则：返回 `Nothing solid this window` 是诚实的无证据判定，如实略过，不围绕空结果编造话题。

### 2. `person` 关键人物追踪
- **定义**：追踪某个人的公开行为与社区评价——新职位、立场表态、GitHub 合并记录、在研项目、高赞评论。
- **触发信号**：人名 + 「在做什么 / 动态 / 立场 / 加入」；典型：Peter Steinberger 加入 OpenAI Codex、反对 Anthropic 禁第三方智能体、GitHub 合并 23 PR（85% 合并率）、开发 LobsterOS。
- **命令骨架**：`env EXCLUDE_SOURCES=x python skills/last30days/scripts/last30days.py "<人名>" --github-user <handle> --x-handle <handle> --subreddits "<相关板块>" --auto-resolve --emit=compact --save-dir=...`
- **主要数据源**：GitHub（PR/commit/profile）、X 本人发帖与回复、Reddit 社区评论、Wikidata。
- **产出形态**：`What I learned:` 叙述 + 本人第一方帖子（一手信号）+ 高赞社区原话 + 关键数字（PR 数、赞同票）。
- **时效价值**：高——官方渠道（LinkedIn/官网）不会披露的即时动向；`interaction:→@handle` 标签表示本人互动，是关系信号。

### 3. `company` 企业战略信号
- **定义**：默认公司运行会自动附带招聘摘要（Jobs Digest）、专利摘要（Patent Digest）、股价行，由智能体提炼成 **Jobs Page Secret Signals** 与 **Patent Secret Signals**——从「反常 + 具体 + 难撤回」的岗位/专利里读出公司未公开的方向。
- **触发信号**：公司名 + 「在做什么 / 布局 / 信号 / 秘密信号」；典型：Apple 新总监职位测试「请求是否触发经合作伙伴 API 和金融系统完成的交易」→ 为能完成购买的助手做质检；专利「点按保存的房间照片里的设备即可改变其状态」。
- **命令骨架**：`env EXCLUDE_SOURCES=x python skills/last30days/scripts/last30days.py "<公司名>" --auto-resolve --emit=compact --save-dir=...`（公司名会自动触发 jobs/patent lane 与 Yahoo Finance 股价）
- **主要数据源**：公司自有 ATS 招聘板、USPTO 专利、Yahoo Finance 股价、Polymarket、Reddit/HN 讨论。
- **产出形态**：主题叙述 + 至多 2 条 Jobs/Patent Secret Signals（每条 2 句：招什么/意味着什么、专利是什么/意味着什么）+ Polymarket 赔率（如「Apple 年底成全球最大公司 91%」）。
- **时效价值**：很高——招聘/专利是领先指标；措辞须是「可能/暗示」而非「已决定/将发布」，并注明是公开岗位而非已招到人或官方公告。

### 4. `hiring` 招聘信号
- **定义**：`--hiring-signals` 是 jobs-only 的聚焦模式，只读公司自有招聘板，输出战略主题分组与 Jobs Digest。
- **触发信号**：`--hiring-signals`、公司名 + 「招聘报告 / 招人透露什么」；典型：Alphabet「YouTube Ads Agentic Buyflows」产品经理职位 + 股价 30 天 -17.6%（同期标普 500 -3.6%，最差 Oct 29 -12.6%）。
- **命令骨架**：`python skills/last30days/scripts/last30days.py "<公司名>" --hiring-signals --emit=compact --save-dir=...`（jobs 专用，跳过多源 plan；若要招聘+社区情绪，加 `--search=reddit,x,jobs`）
- **主要数据源**：公司自有 ATS（Greenhouse/Ashby/Lever/Workday 等）/ careers 页 JSON-LD，大公司含 Apple/Google/Amazon 自有接口；Yahoo Finance。
- **产出形态**：`# {Company} - Hiring Signals` 标题 + 最强战略信号（常是「新赌注」）→ 规模信号 → Secret Signals。
- **时效价值**：中高——对早期初创最强，大公司噪声多；权重看「新颖度/偏离基线」而非岗位数量（2 个从未做过的领域 > 50 个核心岗位）。

### 5. `comparison` 横向对比 / 选型
- **定义**：`X vs Y vs Z` 触发并行多路研究，产出架构/记忆/安全性/适用场景的横向对比表。
- **触发信号**：`vs`、`对比`、`比较`、`怎么选`、`替代`；典型：OpenClaw（执行层，35.1 万 Star）/ Hermes（会自我改进的大脑，3.1 万）/ Paperclip（组织结构图，4.9 万）——“并非竞品，而是不同层次”。
- **命令骨架**：`env EXCLUDE_SOURCES=x python skills/last30days/scripts/last30days.py "A vs B vs C" --emit=compact --save-dir=...`；`--competitors` 让引擎自动发现 N 个同类实体再横向 fan-out。
- **主要数据源**：GitHub API 实时 Star（非过期博客）、Reddit/X 口碑、Web。
- **产出形态**：强制标题 `# A vs B vs C: What the Community Says` + `## Quick Verdict` / 各实体 `##` / `## Head-to-Head` / `## The Bottom Line` / `## The emerging stack`。
- **时效价值**：高——技术选型决策；Star 数注明来自 GitHub API 实时数据。

### 6. `breaking` 突发 / 文娱事件
- **定义**：围绕突发热点事件汇总多维信号——官方动向、社区反应、市场/预测赔率、文化产品表现。
- **触发信号**：突发事件、名人、演出/签证/专辑等；典型：Kanye West 英国拒签、Wireless Festival 取消、赞助商离场，但《BULLY》Billboard 第二；Fantano 回归评测 65.3 万观看；Polymarket「还会再发推吗」86%。
- **命令骨架**：`env EXCLUDE_SOURCES=x python skills/last30days/scripts/last30days.py "<事件或人物>" --auto-resolve --emit=compact --save-dir=...`
- **主要数据源**：Reddit（主题数）、YouTube（视频数）、X、Polymarket、Web。
- **产出形态**：事件时间线 + 关键数字（如「23 个 Reddit 主题、17 个视频、8.6 万赞同」）+ 预测市场赔率。
- **时效价值**：最高——事件进行中；注意事实可能快速变化，标注核验时点。

### 7. `geopolitics` 地缘宏观
- **定义**：地缘冲突、能源、宏观政策的舆情与市场化预期交叉验证。
- **触发信号**：战争、冲突、油价、制裁、停火；典型：Iran vs USA 战争第 38 天、霍尔木兹海峡、油价 126 美元/桶、IEA 称史上最大供应中断、Polymarket 停火概率 74%。
- **命令骨架**：`env EXCLUDE_SOURCES=x python skills/last30days/scripts/last30days.py "<地缘事件>" --auto-resolve --emit=compact --save-dir=...`（公司/国家实体会自动带 Yahoo Finance 与 Polymarket）
- **主要数据源**：Polymarket、Yahoo Finance、X、Reddit、HN、Web。
- **产出形态**：态势叙述 + 最多 3 条赔率/价格行 + 关键数字。
- **时效价值**：最高——每日变化；赔率与油价均为核验时点快照。

### 8. `travel` 旅行 / 地点情报
- **定义**：去某地点/主题公园/展会前的实用情报——扩建工程、排队时长、票价/年票、停运公告。
- **触发信号**：地名 + 「值不值得去 / 排队 / 攻略 / 最新」；典型：Universal Epic Universe「Project 680」许可、Mine-Cart Madness 平均排队 148 分钟、年票未推出惹不满、Stardust Racers 停运至 4 月 5 日。
- **命令骨架**：`env EXCLUDE_SOURCES=x python skills/last30days/scripts/last30days.py "<地点>" --auto-resolve --emit=compact --save-dir=...`
- **主要数据源**：Reddit（当地 subreddit）、YouTube、X、Web（官方公告/许可记录）。
- **产出形态**：实用要点清单 + 等待时间/日期等硬信息 + 来源链接。
- **时效价值**：中——出行前查；排队时长、停运日期须以官方当前公告为准。

### 9. `learning` 快速学习 / 提示词
- **定义**：从社区验证有效的方法里提炼方法论，产出可直接用的提示词或操作要点。
- **触发信号**：`prompting`、`提示词`、`怎么用`、`快速学习`；典型：Nano Banana Pro prompting——JSON 结构化提示词取代标签堆砌、嵌套格式避免「概念串色」、编辑优先优于反复重生成，最后严格据社区方法写一条生产级提示词。
- **命令骨架**：`env EXCLUDE_SOURCES=x python skills/last30days/scripts/last30days.py "<主题> prompting" --auto-resolve --emit=compact --save-dir=...`
- **主要数据源**：X（创作者实操）、Reddit、YouTube、Web。
- **产出形态**：PROMPTING 输出类型——`What I learned:` + 社区验证模式 + 一条可生产使用的提示词。
- **时效价值**：中高——跟着工具版本迭代；提示词须注明适用模型/版本。

### 10. `recommendations` 产品推荐 / 选型
- **定义**：对「某类里哪个值得用」给出排序与理由，基于近期真实口碑而非广告。
- **触发信号**：`best`、`推荐`、`哪个好用`、`值得用吗`。
- **命令骨架**：`env EXCLUDE_SOURCES=x python skills/last30days/scripts/last30days.py "best <品类>" --auto-resolve --emit=compact --save-dir=...`
- **主要数据源**：Reddit、X、HN、GitHub、Web。
- **产出形态**：排序后的推荐项 + 每项证据与适用场景。
- **时效价值**：中——工具迭代快，注明核验时点。

### 11. `general` 通用舆论研究（兜底）
- **定义**：不属于以上类型的普通话题研究，回答「大家最近怎么看这件事」。
- **命令骨架**：`env EXCLUDE_SOURCES=x python skills/last30days/scripts/last30days.py "<话题>" --auto-resolve --emit=compact --save-dir=...`
- **产出形态**：`What I learned:` + 关键模式 + 社区原话 + 引擎 footer。
- **守门规则**：若引擎判定 `Nothing solid this window`，给简短的无发现说明，保留 footer 与邀请，绝不从被拒证据里编造结论。

---

## 每日编排与轮换策略

定时任务「全球资源速递日报」（每日 05:00）的【今日领域动态】板块采用**雷达层 + 轮换层**：

**雷达层（每日必跑）**：全局浅发现 1 条（13s）→ 产出约 10 条当日跨平台热点，作为「今日热点雷达」，永远新生、不重复。

**轮换层（每天 1 个主题类型，从当天雷达结果里挑真实热点作为深挖对象）**：

| 星期 | 轮换类型 | 深挖命令类型 | 说明 |
|---|---|---|---|
| 周一 | company + hiring | 公司默认运行 + `--hiring-signals` | 一周开始看公司战略与招聘信号 |
| 周二 | person | 人物模式 | 关键人物动态 |
| 周三 | comparison + recommendations | vs 模式 / 推荐 | 技术选型决策 |
| 周四 | learning | 提示词模式 | 快速学习与提示词工程 |
| 周五 | geopolitics + breaking | 地缘/突发 + Polymarket | 周末前的世界大势与热点 |
| 周六 | travel | 地点情报 | 出行/消费情报 |
| 周日 | trending（深度三步协议） | discovery 三步 | 一周趋势复盘 + 双角度 |

**约束**：
- 轮换对象必须是当天雷达结果里真实存在的话题，或当天确有公开信号的对象；不得为凑类型硬编一个冷门实体。
- 当天该类型无料（引擎返回无证据），如实略过并在「核验与缺口」说明，不虚构。
- 领域动态板块合计控制在 8～12 条：雷达层约 10 条 + 轮换层精选 2～4 条（去重后）。
- 用户是前端研发经理，关注前端架构/AI 工程/团队管理/技术管理：选话题与排序时，在同类里优先与这些关注点相关的条目。

---

## 合规与降级

- 只收录公开合法来源；不提供盗版、破解、账号共享、付费墙绕过或网络访问规避内容。
- 引用第三方内容保留原链接与作者/机构署名，按其许可协议使用。
- 平台改版、下架或登录/付费/地区限制以页面当前状态为准，逐条标注。
- 任一 last30days 命令失败（Python/配置/网络/X 超时），不阻塞任务：在邮件领域动态板块如实写明失败原因，继续产出 9 类资源清单，不得虚构动态条目。
