# vite-vuln-audit 变更记录

## 1.2.0 — 2026-12-11

### 为什么改

两个问题：

1. 多个项目里存在 `.gitpod.yml` / `.devcontainer/devcontainer.json` 这类**隐藏文件/目录**，通用文件遍历 `listFiles()` 会因 dot 过滤跳过它们。结果真实配置了 gitpod `open-preview` 公网预览的项目没被识别成 A 档，被误降到 C 档——可达性分级漏判了最该紧急处理的一类。
2. 扫描结果缺少"这个项目是不是自己负责维护的资产"这一维度。企业目录下大量放着 fork 自开源或外部拉取的参考代码（`vue-vben-admin` 等），它们 git origin 是公网、带 LICENSE，但可能已是生产资产；也可能是纯参考、不该由用户修。一刀切按目录或按来源过滤都会误伤，需要把判断权留给用户。

### 新增

- **`origin` 来源归属字段**（`reach` 输出）：与 A/B/C 可达性分级**正交**的辅助标签，分 `enterprise`（企业内网仓库）/ `external`（外部开源仓库）/ `unknown`（证据不足），附 `originLabel` / `originEvidence` / `remote`。`meta.originSummary` 给三级统计。
- **`detectOrigin()` 判定逻辑**，优先级从高到低：
  - git origin 命中公网托管域名（`PUBLIC_HOST_RE`：github.com / gitee.com / gitlab.com / bitbucket.org / coding.net / gitea / codeberg.org / csdn.net）→ `external`，**不看目录**（企业目录下也常放外部开源参考代码）；
  - 命中内网 IP / 内网域名（`INTERNAL_HOST_RE`：10./172.16-31./192.168.、localhost、`*.local/lan/corp/internal`、内网/intranet/oa.）→ `enterprise`；
  - 无 git：外部拉取区（`EXTERNAL_DIR_RE`：my-projects / demo / playground / reference / vendor）→ `external`；企业业务目录 → `enterprise`；根目录有 LICENSE → `external` 弱判；都不满足 → `unknown`。
  - monorepo 子包无独立 git 时，`git remote get-url origin` 会向上继承父仓库 remote，能正确标注子包归属。
- **`listCloudIdeFiles()` 专项扫描**：只认云 IDE 配置文件名（`.gitpod.yml` / `devcontainer.json` / `.replit` / `.stackblitzrc` / `cloud9.yml` 等），目录仅递归云 IDE 相关隐藏目录（`.devcontainer/` 等），仍用 `SKIP_DIRS` 排除 `.git` / `node_modules`，不再依赖会被 dot 过滤的 `listFiles()`。
- **输出增强**：`reach` 清单每行附来源归属与证据；A 档且 `external` 的项目追加提示——"若仅参考/二开、未纳入自身运维可忽略；若已作为自有资产部署请照常升级"；新增来源统计行与 `originNote` 说明。
- selftest 断言由 29 项增至 **40 项**：新增隐藏 `.gitpod.yml` 扫描与 A 档回归断言、公网/内网 host 正则断言、无 git 的四种 fallback 归属断言。

### 变更

- 核心原则从"两层判定"改为"三层判定"（`exposure` / `reachability` / `origin`），明确 `origin` 只贴标签、不改变分级、不自动降级或剔除。
- 工作流步骤 5 扩展为"可达性分级 + 来源归属"；子命令表同步 `reach` 说明与 `selftest` 断言数（29→40）。
- 边界约束新增两条：「隐藏文件必须扫到」（勿回退为通用遍历）与「来源归属的判据与边界」。
- 输出模板「可达性报告」新增来源归属列、来源统计行与分级建议调整（先修 A 档 `enterprise`，A 档 `external` 交用户判断）；关键认知补"可达 ≠ 该修"。
- 强制提示新增 `origin` 是辅助标签的免责声明。
- `references/vulnerability-data.md`：6.2 反误报规则补「隐藏文件必须专项扫描」；新增第 7 节「来源归属判定」（判定规则表、为什么不自动过滤 external、实现位置）；原「数据来源」顺延为第 8 节。
- `skill.json`：version `1.1.0` → `1.2.0`，updated `2026-12-11`，description 补来源归属说明，新增触发词「哪些是外部仓库拉的项目」。

### 边界

`origin` 是**辅助标签**，不是"是否需要修"的判定：企业项目可能 fork 自开源（git 为公网、带 LICENSE），外部项目也可能已被纳入自有运维。标记 `external` 只提示、不自动降级或剔除，最终由用户决定。可达性分级仍是静态启发式，证不了公网 IP / 安全组 / NAT。

### 发布

- selftest：40 通过 / 0 失败。
- 源目录 `E:\Font-End-Projects\OpenSkills\skills\vite-vuln-audit` 的另一个会话中完成优化，手动同步 4 个文件（SKILL.md / skill.json / references/vulnerability-data.md / scripts/vite-vuln-audit.js）到仓库，CHANGELOG.md 保留仓库版本并追加本条。
- 提交与推送：见本节下方提交记录。

## 1.1.0 — 2026-12-11

### 为什么改

三处判定偏差会造成实质误导或修复失败：

1. 旧版把「配置层命中 `--host` / `server.host`」直接表述为"暴露到网络 / 满足利用条件"。但官方公告的唯一前置条件（`AT:P`）是配置开关，回答的是"是否计入受影响范围"，不是"能否从公网连进来"。多数企业项目为了容器/局域网联调加了 `--host 0.0.0.0`，生产其实走 build + nginx 静态托管，dev server 根本不在对外链路里——按旧口径会被误判成最高优先级。
2. 8.2.x 的修复版本按公告写成 `8.2.5`，但 npm 从未发布 8.2.5（序列为 8.2.0 → 8.2.1 → 8.2.2 → 8.2.4 → 8.2.6），照抄公告会导致 `npm install -D vite@8.2.5` 直接失败。
3. 缺少对"dev server 是否真的进入对外链路"的判断，用户拿到扫描报告后无法排修复优先级。

### 新增

- **`reach` 子命令**：对受影响项目做静态可达性 A/B/C 分级并附逐项证据（文件路径 + 配置行）。A 档 P0 紧急（进入容器 CMD / nginx 反代 / 公网隧道 / 云 IDE），B 档 P1 中优先（企业多环境，生产走 build + nginx 静态托管），C 档 P2 低优先（本地 / Demo 无对外链路）。默认不主动跑，用户追问"是否公网可达 / 哪些紧急"时执行。参数 `vue_only` 支持只分析 Vue 项目。
- **反误报规则**，固化在 `isViteDevProxy()` / `dockerfileRunsDev()` 及 selftest 断言中：
  - 后端网关端口（35002 / 35003）、`svc.cluster.local`、`dev.local.com` 不算 vite dev server；
  - `FROM nginx + ADD dist` 即使文件名叫 `Dockerfile.dev` 也是静态托管，不算 dev 对外；
  - lock 文件里的 sha512 完整性哈希含 `frp` 等子串不算隧道配置；
  - 空占位云 IDE 配置（无 `ports` / `open-preview` / `forwardPorts`）不算 A 档；
  - 仅后端代理共现不算企业系统，须与多环境 Dockerfile 或企业业务目录共现才升 B 档。
- **`references/vulnerability-data.md` 第 2 节重写**：补官方公告 Impact 原文、`CVSS:4.0` 向量中 `AT:P` 的含义、配置层判定与真实可达性的区别、公告 PoC 攻击链（虚拟模块未转义 → `/@fs` 绕过 `server.fs` 读取 → `new Worker` / `import.meta.glob` 的 `eval` 服务端求值 → `globalThis.process.getBuiltinModule` 绕过）、以及 8.2.x 修复版本勘误。
- **输出模板新增「可达性报告（reach）」**：口径说明 → 三级统计与证据清单 → 关键认知（配置命中 ≠ 公网可达 ≠ 一定紧急）→ 分级建议。
- selftest 断言由 17 项增至 **29 项**，覆盖上述全部反误报规则。

### 变更

- scan 统计项「暴露到网络」→「配置层命中数」；受影响清单列「暴露面」→「配置层命中」。对外措辞禁止写成"暴露 / 公网可达"。
- 8.2.x 修复目标 `8.2.5` → **`8.2.6`**（对照表、风险示例、脚本常量同步修正）。
- 工作流插入可选步骤 5（`reach`），原步骤 5～7 顺延为 6～8；参数表与子命令表同步补 `reach` / `vue_only`。
- 核心原则新增「两层判定、绝不混淆」与「可达性只给证据分级」；强制提示新增配置层措辞约束与 A/B/C 静态分级免责声明。
- `skill.json`：version `1.0.0` → `1.1.0`，updated `2026-12-11`，新增触发词「vite 漏洞哪些公网可达」「dev server 可达性分级」。

### 边界

`reach` 是静态启发式，只回答"仓库配置里有没有对外入口"，证不了公网 IP / 安全组 / NAT，也不能替代运行时网络核查。分级仅用于排修复优先级，不构成"已确认安全"的结论；任何档位都建议升级，并关闭不必要的 host 绑定。曾有公网暴露的项目仍需人工评估 `.env` / API Key / 令牌是否轮换。

### 发布

- selftest：29 通过 / 0 失败。
- `validate-skills.ps1`：9 个技能全绿。
- 提交 `80f3643` feat(skill): upgrade vite-vuln-audit to 1.1.0，已推送 origin/main。

## 1.0.0 — 2026-12-03

初始版本，随仓库初始化入库。

- 扫描指定目录下所有 Vue / Vite 项目，按 `node_modules/vite/package.json` > lock 文件 > `package.json` 声明的优先级判定实际安装版本，标注版本来源与是否近似。
- 按 GHSA-p4f5-76q4-ffq7 的受影响区间给出官方修复版本与低 / 中 / 高风险分级；补丁级低风险、跨 minor 中风险、Vite 4/5 → 6.4.6 跨大版本高风险。
- 一键修复：备份 → 改写版本 → 包管理器重装 → 核对实际版本 → `run build` 验证 → 可选 dev 冒烟；任一步失败自动回滚，业务代码零改动。
- 7 个子命令中的 `scan` / `verify` / `fix` / `selftest`（另 3 个为帮助与内部命令），selftest 17 项断言。
- 零第三方依赖，仅 Node >= 16。
