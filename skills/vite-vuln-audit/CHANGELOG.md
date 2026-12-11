# vite-vuln-audit 变更记录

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
