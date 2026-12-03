# 资源检索词典（9 大类）

本文件是 `SKILL.md` 的附属检索词典，供「工作流程」第 2 步读取。

约定：

- 每个类目给「检索式模板 → 平台入口 → 排序筛选 → 常见坑 → 已核验资源表」五段。
- 已核验资源表每条含四列：资源名 / 说明 / 链接 / 来源与核验。链接均为本次执行（2026-11-18）可访问地址；「来源」列给出核验依据的超链接。
- 核验状态：`PASS`（已打开确认内容）、`GATED`（页面可访问但需登录 / 同意条款 / 地区条件）、`EVIDENCE`（依据权威搜索结果与官方文档确认存在，未逐页打开）。
- 用户原文里的三个 `t.co` 短链无法反推目标地址，按「不凭记忆拼 URL」原则不照抄；其表达的检索意图（`site:域名 关键词` / `site:github.com awesome 关键词` / `关键词 filetype:pdf`）在 operators 类目用官方文档等价还原。
- 不收录盗版、破解、账号共享、付费墙绕过与网络访问规避内容。

---

## 1. Telegram 社群（`telegram`）

**解决**：文件型合集、更新流、行业频道；很多资源只在频道里流转，搜索引擎抓不到。

**检索式模板**

- 应用内全局搜索：`主题 course` / `主题 ebook` / `主题 paper` / `主题 channel`
- Google 兜底：`site:t.me "主题"`、`site:t.me "主题 filetype:pdf"`
- 找到优质频道后：顺着「历史消息 → 置顶 → 转发来源」继续挖，一处频道常指向一个资源网络。

**排序与筛选**：优先看「最后发布时间」（>2～3 周沉默视为僵尸频道）、广告占比、互动/订阅比；订阅数只是面子指标。

**常见坑**：把订阅数当质量；目录站收录的是公开频道，私密/邀请制频道不在列；加频道前先看置顶说明与规则。

**已核验资源表（7 条）**

| 资源 | 说明 | 链接 | 来源与核验 |
|---|---|---|---|
| TGStat | 最大的 Telegram 频道/群组目录与数据分析站，看增长曲线、发帖频率、转发率，用来判断频道是否活跃 | https://tgstat.com/ | 来源：https://tgstat.com/ · 2026-11-18 · EVIDENCE |
| Telemetr | 频道活跃度与趋势排名，支持按分类检索、频道并排对比 | https://telemetr.io/ | 来源：https://lightningxvpn.com/blog/cn/telegram-channel-search-cn · 2026-11-18 · EVIDENCE |
| TelegramChannels.me | 分类清晰的目录式布局，适合主题浏览和新手快速发现 | https://telegramchannels.me/ | 来源：https://lightningxvpn.com/blog/cn/telegram-channel-search-cn · 2026-11-18 · EVIDENCE |
| TLGRM | 老牌多语言频道目录，适合国际/多语言与小众主题 | https://tlgrm.eu/channels | 来源：https://telegramxmod.com/?p=229 · 2026-11-18 · EVIDENCE |
| TGDirectory | 目录式导航，便于浏览新提交与小型利基频道 | https://tgdirectory.com/ | 来源：https://lightningxvpn.com/blog/cn/telegram-channel-search-cn · 2026-11-18 · EVIDENCE |
| TgramLink | 百万级群组/频道索引，机器人 `/start` 后输入关键词检索 | https://tgramlink.com/ | 来源：https://telegramxmod.com/?p=229 · 2026-11-18 · EVIDENCE |
| 公开频道网页预览 | 免登录读某频道公开历史消息：`t.me/s/{channel}` | https://t.me/s/duolingo | 来源：https://telegramxmod.com/?p=229 · 2026-11-18 · GATED（仅公开频道，浏览器预览） |

---

## 2. Discord 圈子（`discord`）

**解决**：一手问答、内测资格、项目官方支持；开源项目、AI 工具、独立开发者的主阵地。

**检索式模板**

- 官方发现：`主题 community`；第三方目录：`主题 faq` / `主题 tutorials` / `主题 developers`
- 社交话题页（对应原文 hashtag 思路）：`#resources` / `#faq` / `#tutorials`
- 项目官网、GitHub README、Subreddit、YouTube 简介里的长期邀请链接优先于聚合站。

**排序与筛选**：Verified / Partnered 徽章是信任信号但非必需；看最近是否有人真实讨论、规则是否清晰、邀请是否过期。

**常见坑**：成员数虚高、Promoted 位是广告不是推荐、`bump` 只代表目录活跃不代表社区健康。

**已核验资源表（7 条）**

| 资源 | 说明 | 链接 | 来源与核验 |
|---|---|---|---|
| Discord 官方服务器发现 | 官方目录，按 Gaming/Education/Science & Tech 等分类，最安全的起点 | https://discord.com/servers | 来源：https://www.itechguides.com/how-to-find-discord-servers-to-join/ · 2026-11-18 · EVIDENCE |
| DISBOARD | 最大的第三方 Discord 服务器目录，擅长小众/语言/兴趣社区，按 tag 与 bump 时间筛 | https://disboard.org/ | 来源：https://disboard.org/ · 2026-11-18 · PASS |
| Top.gg 服务器目录 | 偏排行与投票的热门社区，适合游戏/社交/技术/音乐方向 | https://top.gg/servers | 来源：https://www.itechguides.com/how-to-find-discord-servers-to-join/ · 2026-11-18 · EVIDENCE |
| Discord Me | 支持按主语言（含中文、日文等）与细分 tag 过滤的独立目录 | https://discord.me/ | 来源：https://www.itechguides.com/how-to-find-discord-servers-to-join/ · 2026-11-18 · EVIDENCE |
| X 话题 · #resources | 资源类话题聚合，创作者常在此分享频道/仓库链接 | https://x.com/hashtag/resources | 来源：用户原文（hashtag/resources） · 2026-11-18 · GATED（需登录） |
| X 话题 · #faq | 常见问题话题聚合，沉淀大量一手答疑 | https://x.com/hashtag/faq | 来源：用户原文（hashtag/faq） · 2026-11-18 · GATED（需登录） |
| X 话题 · #tutorials | 教程话题聚合，适合发现系列化教学内容 | https://x.com/hashtag/tutorials | 来源：用户原文（hashtag/tutorials） · 2026-11-18 · GATED（需登录） |

---

## 3. Reddit 经验（`reddit`）

**解决**：真实踩坑、入门路径、 detox 后的「普通人结论」；评论区常比正文更有料。

**检索式模板**

- `主题 beginner guide` / `主题 best resources` / `主题 mistakes`
- `site:reddit.com 主题 "free course" after:2025`
- 组合技巧：搜 `主题 course completed` / `主题 finished thoughts`，看完成者复盘而非第一周印象。

**排序与筛选**：进社区按 `Top — Past Year` 排；先读 subreddit 的 Wiki/FAQ（"where do I start" 往往已被回答上千次），再发帖。

**常见坑**：Reddit 原生搜索弱，能用 `site:reddit.com` 走 Google 就别用站内；避免 `All Time`（过时免费资源仍在榜）；别把个例当结论。

**已核验资源表（7 条）**

| 资源 | 说明 | 链接 | 来源与核验 |
|---|---|---|---|
| r/MachineLearning | 旗舰 ML 社区，论文与研究讨论；新手问题进每周串帖 | https://www.reddit.com/r/MachineLearning/ | 来源：https://www.deadsubs.com/best/machine-learning-subreddits · 2026-11-18 · EVIDENCE |
| r/learnmachinelearning | 初学者与自学者首选，路线图、课程推荐、项目反馈 | https://www.reddit.com/r/learnmachinelearning/ | 来源：https://aitooldiscovery.com/guides/learn-ai-reddit · 2026-11-18 · EVIDENCE |
| r/LocalLLaMA | 本地大模型实操：微调、推理、评测，一手经验密度极高 | https://www.reddit.com/r/LocalLLaMA/ | 来源：https://www.deadsubs.com/best/machine-learning-subreddits · 2026-11-18 · EVIDENCE |
| r/datascience | 应用型 ML 与数据科学职业讨论，免费课程路径常在此被评测 | https://www.reddit.com/r/datascience/ | 来源：http://course.careers/course-reviews/best-free-online-courses-reddit · 2026-11-18 · EVIDENCE |
| r/learnprogramming | 编程入门问答与资源汇总，Wiki 极全 | https://www.reddit.com/r/learnprogramming/ | 来源：http://course.careers/course-reviews/best-free-online-courses-reddit · 2026-11-18 · EVIDENCE |
| r/FreeEBOOKS | 限时免费电子书与永久免费书源聚合 | https://www.reddit.com/r/FreeEBOOKS/ | 来源：http://course.careers/course-reviews/best-free-online-courses-reddit · 2026-11-18 · EVIDENCE |
| Google 站内检索式 | `site:reddit.com 主题 beginner guide`，绕过站内弱搜索 | https://www.google.com/advanced_search | 来源：https://support.google.com/websearch/answer/2466433 · 2026-11-18 · EVIDENCE |

---

## 4. GitHub 学习仓（`github`）

**解决**：系统性清单、路线图、可跑代码；不会写代码也能用，README 本身就是教程。

**检索式模板**

- `主题 awesome` / `主题 roadmap` / `主题 resources` / `主题 in:name,description`
- Topics 入口：`https://github.com/topics/{topic}`（如 `topics/awesome`、`topics/learning`）

**排序与筛选**：看 stars 与「最近提交」双指标；同一主题只留信息密度最高的一份；优先官方/长期维护仓库。

**常见坑**：awesome 套娃（一份列表抄另一份）、star 高但已停更、把「清单」当「学会」——清单只是入口。

**已核验资源表（7 条）**

| 资源 | 说明 | 链接 | 来源与核验 |
|---|---|---|---|
| sindresorhus/awesome | 「awesome」原点，各主题优质列表的总索引 | https://github.com/sindresorhus/awesome | 来源：https://github.com/sindresorhus/awesome · 2026-11-18 · EVIDENCE |
| EbookFoundation/free-programming-books | 多语言免费编程书与课程合集，40 万+ star | https://github.com/EbookFoundation/free-programming-books | 来源：https://github.com/EbookFoundation/free-programming-books · 2026-11-18 · EVIDENCE |
| codecrafters-io/build-your-own-x | 「造轮子」教程集合：从零实现数据库/编译器/浏览器等 | https://github.com/codecrafters-io/build-your-own-x | 来源：https://github.com/codecrafters-io/build-your-own-x · 2026-11-18 · EVIDENCE |
| kamranahmedse/developer-roadmap | 可视化学习路线（前端/后端/DevOps/AI），每节点挂资源 | https://github.com/kamranahmedse/developer-roadmap | 来源：https://github.locker/topics/learning · 2026-11-18 · EVIDENCE |
| ossu/computer-science | 用顶尖公开课拼出的免费自学 CS 学位级课程表 | https://github.com/ossu/computer-science | 来源：https://github.com/ossu/computer-science · 2026-11-18 · EVIDENCE |
| donnemartin/system-design-primer | 系统设计入门，面向大厂面试与大规模架构 | https://github.com/donnemartin/system-design-primer | 来源：https://github.com/donnemartin/system-design-primer · 2026-11-18 · EVIDENCE |
| GitHub Topics · learning | 官方主题聚合页，按 star/增速发现学习类仓库 | https://github.com/topics/learning | 来源：https://github.locker/topics/learning · 2026-11-18 · EVIDENCE |

---

## 5. 论文与课程（`academic`）

**解决**：学术前沿、教材级系统学习；加 `syllabus` 能找到大学原版课程大纲。

**检索式模板**

- `主题 survey` / `主题 syllabus` / `site:arxiv.org 主题` / `主题 filetype:pdf`
- 课程：`主题 site:ocw.mit.edu`；MOOC 聚合：`主题 site:classcentral.com`

**排序与筛选**：论文看引用与发表日期，课程看是否有讲义/作业/考试完整材料；优先机构官方发布。

**常见坑**：预印本未经同行评审；付费墙绕过不收录； Coursera/edX 的「免费旁听」与「付费拿证」要分清。

**已核验资源表（9 条）**

| 资源 | 说明 | 链接 | 来源与核验 |
|---|---|---|---|
| Google Scholar | 最大免费学术搜索引擎，跨学科检索论文、引用与免费 PDF | https://scholar.google.com/ | 来源：https://www.ctwp-education.eu.org/university.html · 2026-11-18 · EVIDENCE |
| arXiv | 物理/数学/CS/量化生物预印本，比正式发表早数月 | https://arxiv.org/ | 来源：https://arxiv.org/ · 2026-11-18 · EVIDENCE |
| Zotero | 免费开源文献管理，一键抓取来源、自动格式化参考文献 | https://www.zotero.org/ | 来源：https://www.zotero.org/ · 2026-11-18 · EVIDENCE |
| MIT OpenCourseWare | 2500+ MIT 课程材料，讲义/作业/考试/视频，CC 许可开放 | https://ocw.mit.edu/ | 来源：https://openlearning.mit.edu/courses-programs/mit-opencourseware · 2026-11-18 · PASS |
| Coursera | 斯坦福/耶鲁等大学 MOOC，多数可免费旁听 | https://www.coursera.org/ | 来源：https://www.coursera.org/ · 2026-11-18 · EVIDENCE |
| edX | MIT/Harvard/Berkeley 课程，免费旁听 + 可选付费证书 | https://www.edx.org/ | 来源：https://www.edx.org/ · 2026-11-18 · EVIDENCE |
| Semantic Scholar | AI 驱动的学术搜索，按影响力排序、给相关工作 | https://www.semanticscholar.org/ | 来源：https://www.ctwp-education.eu.org/university.html · 2026-11-18 · EVIDENCE |
| Class Central | 20 万+ MOOC 的搜索引擎，快速找到某课的最佳免费版本 | https://www.classcentral.com/ | 来源：https://www.ctwp-education.eu.org/university.html · 2026-11-18 · EVIDENCE |
| Open Yale Courses | 耶鲁本科完整公开课：哲学/经济/天文/文学，含视频与书单 | https://oyc.yale.edu/ | 来源：https://www.ctwp-education.eu.org/university.html · 2026-11-18 · EVIDENCE |

---

## 6. 电子书与影视（`media`）

**解决**：借阅、书源、片源、片单；图书馆电子借阅与公有领域书是合法免费主力。

**检索式模板**

- 书：`主题 openlibrary` / `主题 gutenberg` / `主题 site:books.google.com`
- 影视：`主题 justwatch` / `主题 letterboxd` / `主题 site:themoviedb.org`

**排序与筛选**：区分「永久拥有（公有领域）」与「图书馆借阅（到期自动归还）」；JustWatch 看播放平台覆盖，Letterboxd 看片单与打分。

**常见坑**：借阅受地区与馆藏限制；Google Books 多数是预览/片段；版权存疑的书源一律不收。

**已核验资源表（11 条）**

| 资源 | 说明 | 链接 | 来源与核验 |
|---|---|---|---|
| Libby | 公共图书馆电子书/有声书/杂志借阅，凭借书证全免费，到期自动归还 | https://libbyapp.com/ | 来源：https://libbyapp.com/welcome · 2026-11-18 · PASS |
| Google Books | 数百万书籍预览与全文，筛 Full view 可找可下载公版书 | https://books.google.com/ | 来源：https://books.google.com/ · 2026-11-18 · EVIDENCE |
| Open Library | Internet Archive 旗下，可编辑书目 + 受控数字借阅 | https://openlibrary.org/ | 来源：https://openlibrary.org/ · 2026-11-18 · EVIDENCE |
| WorldCat | 全球图书馆馆藏联合目录，查某书哪家馆有藏 | https://www.worldcat.org/ | 来源：https://www.worldcat.org/ · 2026-11-18 · GATED（首次需同意条款/Cookie） |
| Project Gutenberg | 7 万+ 公有领域经典电子书，免注册、多格式 | https://www.gutenberg.org/ | 来源：https://www.gutenberg.org/ · 2026-11-18 · EVIDENCE |
| Standard Ebooks | 精校排版的公有领域经典，EPUB/Kindle 格式体验佳 | https://standardebooks.org/ | 来源：https://www.peepstune.com/17-websites-you-should-bookmark-to-download-free-ebooks-legally · 2026-11-18 · EVIDENCE |
| Internet Archive | 扫描书、旧书、历史文献，含可借阅与无限制两类 | https://archive.org/ | 来源：https://archive.org/ · 2026-11-18 · EVIDENCE |
| JustWatch | 一站式查某片在哪个流媒体可看/租/买，含免费专区 | https://www.justwatch.com/ | 来源：https://www.justwatch.com/ · 2026-11-18 · PASS |
| Letterboxd | 社交观影记录、评分与片单，发现「同好片单」 | https://letterboxd.com/ | 来源：https://letterboxd.com/ · 2026-11-18 · PASS |
| IMDb | 影视资料库：演职员、评分、上映信息 | https://www.imdb.com/ | 来源：https://www.imdb.com/ · 2026-11-18 · EVIDENCE |
| TMDB | 开放影视数据库，元数据完整、API 友好 | https://www.themoviedb.org/ | 来源：https://www.themoviedb.org/ · 2026-11-18 · PASS |

---

## 7. 搜索指令（`operators`）

**解决**：跨站精准检索，把「外网」用成搜索引擎而不是另一个信息流。

**检索式模板（原文三条意图的等价还原 + 扩充）**

- `site:域名 关键词`：限定站点，如 `site:t.me "AI tools"`、`site:reddit.com 主题 beginner guide`
- `site:github.com awesome 关键词`：在 GitHub 内找清单/路线图
- `关键词 filetype:pdf`：直找 PDF 文档
- 精确匹配 `"短语"`；排除 `-词`；时间 `before:` / `after:`；标题 `intitle:`；URL `inurl:`

**排序与筛选**：操作符与关键词之间不留空格（`site:x.com` 有效，`site: x.com` 无效）；多个操作符叠加收窄；用 `after:` 过滤过时结果。

**常见坑**：Google 对部分操作符支持度变化，以官方帮助页为准；`filetype:` 命中不等于可下载全文；短链（如 `t.co/xxx`）不可凭空反推目标域名。

**已核验资源表（6 条）**

| 资源 | 说明 | 链接 | 来源与核验 |
|---|---|---|---|
| Google 搜索运算符官方概览 | `site:` / `filetype:` / `imagesize:` 等操作符的官方定义与示例 | https://developers.google.com/search/docs/advanced/debug/search-operators/overview | 来源：https://developers.google.com/search/docs/advanced/debug/search-operators/overview · 2026-11-18 · EVIDENCE |
| Google 缩小搜索范围（中文帮助） | `""` 精确、`site:`、`-` 排除、`before:`/`after:`、`filetype:` 的中文官方说明 | https://support.google.com/websearch/answer/2466433?hl=zh-Hans | 来源：https://support.google.com/websearch/answer/2466433 · 2026-11-18 · EVIDENCE |
| Google 高级搜索 | 图形化填写域名、文件类型、时间、精确短语 | https://www.google.com/advanced_search | 来源：https://www.google.com/advanced_search · 2026-11-18 · EVIDENCE |
| Google 搜索运算符速查表 | 开发者向速查表：基础/高级/代码/时间类操作符与组合示例 | https://github.com/AlexJamesDean/GoogleSearchOperatorCheatsheet | 来源：https://github.com/AlexJamesDean/GoogleSearchOperatorCheatsheet · 2026-11-18 · EVIDENCE |
| Power Searching with Google | Google 官方搜索教学课程，系统练检索式 | https://powersearchingwithgoogle.com/ | 来源：https://powersearchingwithgoogle.com/ · 2026-11-18 · EVIDENCE |
| Google 搜索帮助中心 | 官方搜索功能总入口，操作符变动以此为准 | https://support.google.com/websearch/ | 来源：https://support.google.com/websearch/answer/2466433 · 2026-11-18 · EVIDENCE |

---

## 8. GitHub 每周趋势（`github_trending`）

**解决**：发现本周增速最快的新项目与技术风向；与 `github`（长期经典学习仓）互补——这里看「正在发生什么」，那里看「沉淀下来的好东西」。

**检索式模板**

- 官方周榜：`https://github.com/trending?since=weekly`（本类目主入口，直接产出候选）
- 按语言筛：`https://github.com/trending/python?since=weekly`、`https://github.com/trending/typescript?since=weekly`
- 换时间窗：`https://github.com/trending?since=daily`（日榜）、`?since=monthly`（月榜）
- 兜底检索：`site:github.com/trending 主题`、`GitHub trending weekly 主题 2026`

**排序与筛选**：页面默认按「本周新增 star」排序；看三指标——本周新增 star（爆发力）、总 star（存量）、语言/话题（是否对口）。同为 Agent Skills / AI 工具的项目本周扎堆时，只留信息密度与官方性最高的 1～2 条，避免刷屏。

**常见坑**：短期热度≠长期质量，榜单是快照不是背书；fork 数异常高可能是营销/活动仓库；带「star this for X」诱导的要警惕；榜单为动态页，条目随时变动，必须标注核验时点并写「以页面当前显示为准」。

**时效约束**：本类目强时效，`freshness_days` 默认窗口内才收录；每条注明「本周新增 star N」，排名与数值以本次核验时点为准。

**已核验资源表（周榜入口 2 条 + 2026-11-19 样例仓库，均为 PASS）**

| 资源 | 说明 | 链接 | 来源与核验 |
|---|---|---|---|
| GitHub Trending · 周榜 | 官方周榜主入口，按本周新增 star 排序，可按语言/时间窗筛选 | https://github.com/trending?since=weekly | 来源：https://github.com/trending?since=weekly · 2026-11-19 · PASS |
| GitHub Trending · Python 周榜 | 语言维度的周榜切片，适合锁定 AI/数据方向 | https://github.com/trending/python?since=weekly | 来源：https://github.com/trending/python?since=weekly · 2026-11-19 · EVIDENCE |
| GoogleChrome/modern-web-guidance-src | 让 coding agent 跟上最新 Web 最佳实践，本周 +7257 star | https://github.com/GoogleChrome/modern-web-guidance-src | 来源：周榜 · 2026-11-19 · PASS |
| meta/astryx | Meta 开源、可完全定制、agent-ready 的设计系统，本周 +6250 star | https://github.com/meta/astryx | 来源：周榜 · 2026-11-19 · PASS |
| alibaba/open-code-review | 阿里开源代码评审工具：确定性流水线 + LLM Agent，本周 +4383 star | https://github.com/alibaba/open-code-review | 来源：周榜 · 2026-11-19 · PASS |
| anthropics/skills | Anthropic 官方 Agent Skills 示例库，本周 +4381 star | https://github.com/anthropics/skills | 来源：周榜 · 2026-11-19 · PASS |

---

## 9. AI 智能体真实案例库（`agent_cases`）

**解决**：「买 / 搭完 AI 智能体，不知道拿来干什么」的落地灵感痛点。每天从 X / Reddit / Hacker News 等抓取网友真实跑通的 Agent 玩法，无付费墙。与 `github`（看代码）/ `github_trending`（看项目热度）不同——这里看「别人拿 Agent 干成了什么活」，附场景、效果、原始来源与可复用提示词。

**检索式模板**

- 每日新增（主入口）：`https://agentusecases.ai/new`（按日期倒序，如 `Nov 18, 2026 · 25 new`）
- 按业务类目：`https://agentusecases.ai/topics`（主题总览）→ `/topics/money`（赚钱）/ 研发 / 销售 / 生活管理等
- 按 Agent 类型：`https://agentusecases.ai/agents/{name}`（`claude-code` / `meta-muse` / `chatgpt-agent` / `operator` / `codex` / `grok-bot` / `gemini` …）
- 按主题合集：`https://agentusecases.ai/collections/{name}`（如 `ai-trading`）
- 按类目页：`https://agentusecases.ai/category/{cat}`（如 `money`，含条目数与精选）
- 兜底检索：`site:agentusecases.ai 主题` / `site:agentusecases.ai/use-case Agent 场景`

**排序与筛选**：优先「当天新增 `/new`」与带明确日期的条目，保证新鲜度（默认 `freshness_days` 窗口内）；`Trending today` 按读者保存数排序，可作二次筛选。每条看四要素齐不齐：场景描述、效果（多为网友自述）、原始来源链接、`View prompt` 提示词入口。同类目同 Agent 只留信息密度最高、来源最清晰的一条。

**常见坑**：案例里的「收益 / 效果」是网友自述，站点会复核来源但不做独立验证，不得转述为可复现结论或投资 / 决策建议（如 trading 类案例多为模拟盘、样本期短）；`Save` 数是热度不是效果；列表页不展开提示词正文，需点进 `View prompt`；内容按日更新，榜单与条目数为核验时点快照，标注「以页面当前显示为准」。

**时效约束**：本类目强时效，优先 7 天内新增（`/new` 页按日期取）；每条注明「收录于 YYYY-MM-DD」并写「以页面当前显示为准」。

**已核验资源表（9 条 · 2026-11-19 · 均 PASS）**

| 资源 | 说明 | 链接 | 来源与核验 |
|---|---|---|---|
| Agent Use Cases · 首页 | 站点入口：Trending today（按保存数）、Latest finds、今日新增数、类别浏览；无付费墙 | https://agentusecases.ai/ | 来源：https://agentusecases.ai/ · 2026-11-19 · PASS |
| Agent Use Cases · 每日新增 | 按日期倒序的新用例流（如 Nov 18 · 25 new、Nov 17 · 21 new），每日策展主入口 | https://agentusecases.ai/new | 来源：https://agentusecases.ai/new · 2026-11-19 · PASS |
| Agent Use Cases · 主题总览 | 业务类目（赚钱 / 生活管理 / 研发 / 销售等）的聚合入口，按主题下钻 | https://agentusecases.ai/topics | 来源：https://agentusecases.ai/topics/money · 2026-11-19 · PASS |
| Agent Use Cases · Money 类目 | 示例类目页：170 条真实案例，含原始来源链接与精选排序 | https://agentusecases.ai/category/money | 来源：https://agentusecases.ai/category/money · 2026-11-19 · PASS |
| Agent Use Cases · Money 主题精选 | 类目 Top 案例 + FAQ（含条数、常见 Agent、来源复核与提交审核说明） | https://agentusecases.ai/topics/money | 来源：https://agentusecases.ai/topics/money · 2026-11-19 · PASS |
| Agent Use Cases · AI 交易合集 | 主题合集示例：股票 / 加密 / 期权 / 组合相关的 Agent 用例聚合 | https://agentusecases.ai/collections/ai-trading | 来源：https://agentusecases.ai/topics/money · 2026-11-19 · EVIDENCE |
| Agent Use Cases · Claude Code 案例 | 按 Agent 类型筛选的示例（`/agents/{name}` 模板，换名可筛 Meta Muse / ChatGPT Agent / Operator 等） | https://agentusecases.ai/agents/claude-code | 来源：https://agentusecases.ai/ · 2026-11-19 · EVIDENCE |
| 单条案例页（示例：AI 自主交易） | 单条案例结构：场景 + How it went 效果 + Agent 标签 + `View prompt`；体现来源复核 | https://agentusecases.ai/use-case/let-ai-models-trade-stocks-autonomously-with-1k-each | 来源：https://agentusecases.ai/topics/money · 2026-11-19 · PASS |
| 站点邮件订阅（每日 5 条含提示词） | 官方每日邮件：`Get 5 like these every morning`，每条含 prompt；非付费墙，可随时退订 | https://agentusecases.ai/ | 来源：https://agentusecases.ai/ · 2026-11-19 · PASS |
