#!/usr/bin/env node
/**
 * vite-vuln-audit — Vite Dev Server RCE 漏洞（GHSA-p4f5-76q4-ffq7, CVSS 9.1）扫描与修复工具
 *
 * 设计目标：
 *   1. 零第三方依赖：仅用 Node.js 内置模块，Node >= 16 即可运行，无需 npm install。
 *   2. 最小改动修复：只改写 package.json 中 "vite" 的版本字符串，不碰业务源码。
 *   3. 安全兜底：修复前备份 package.json + lock 文件；任一步失败自动回滚并重装依赖。
 *   4. 可验证：升级后用包管理器重装依赖、核对实际版本、执行 build 验证（可选 dev 冒烟）。
 *
 * 用法：
 *   node vite-vuln-audit.js scan  <dir> [--json <file>] [--pretty]
 *   node vite-vuln-audit.js fix   <dir> [--all | --select 1,3 | --project <path>] [--dry-run] [--no-build] [--smoke]
 *   node vite-vuln-audit.js verify <dir> [--json <file>]
 *   node vite-vuln-audit.js selftest
 */
'use strict';

const fs = require('fs');
const path = require('path');
const { spawnSync, spawn } = require('child_process');
const readline = require('readline');

// ---------------------------------------------------------------------------
// 常量：漏洞数据（来源见 references/vulnerability-data.md）
// ---------------------------------------------------------------------------
const ADVISORY_ID = 'GHSA-p4f5-76q4-ffq7';
const ADVISORY_URL = 'https://github.com/vitejs/vite/security/advisories/GHSA-p4f5-76q4-ffq7';

// 受影响区间（核心版本，含端点）→ 官方修复版本。顺序敏感：从高到低。
const AFFECTED = [
  { min: '8.3.0', max: '8.3.6', fix: '8.3.7', branch: '8.3.x' },
  { min: '8.2.0', max: '8.2.4', fix: '8.2.5', branch: '8.2.x' },
  { min: '8.0.0', max: '8.1.6', fix: '8.1.7', branch: '8.0.x–8.1.x' },
  { min: '7.0.0', max: '7.3.7', fix: '7.3.8', branch: '7.x' },
  { min: '4.0.0', max: '6.4.5', fix: '6.4.6', branch: '4.x–6.x' },
];

const SKIP_DIRS = new Set([
  'node_modules', '.git', '.svn', '.hg', 'dist', 'build', 'out',
  'coverage', '.vite', '.next', '.nuxt', '.output', 'vendor',
  '.vite-vuln-backup', 'target',
]);

const LOCK_FILE = { npm: 'package-lock.json', pnpm: 'pnpm-lock.yaml', yarn: 'yarn.lock', bun: 'bun.lockb' };

// ---------------------------------------------------------------------------
// 纯函数：版本解析 / 比较 / 判定
// ---------------------------------------------------------------------------
/** 从任意版本声明（^5.4.0 / ~5 / v6.0.1 / 5.4.0-beta.1）提取核心 x.y.z */
function parseCore(v) {
  const m = String(v == null ? '' : v).match(/(\d+)\.(\d+)\.(\d+)/);
  if (!m) return null;
  return { major: +m[1], minor: +m[2], patch: +m[3] };
}

/** 比较 version a 与 b：a<b 返回 -1，a>b 返回 1，相等 0，无法解析返回 null */
function compareVersions(a, b) {
  const pa = parseCore(a), pb = parseCore(b);
  if (!pa || !pb) return null;
  if (pa.major !== pb.major) return pa.major < pb.major ? -1 : 1;
  if (pa.minor !== pb.minor) return pa.minor < pb.minor ? -1 : 1;
  if (pa.patch !== pb.patch) return pa.patch < pb.patch ? -1 : 1;
  // 同为 x.y.z 时，带预发布标识（-beta/-rc/...）视为更低
  const preA = /-/.test(String(a)), preB = /-/.test(String(b));
  if (preA !== preB) return preA ? -1 : 1;
  return 0;
}

function inRange(v, lo, hi) {
  const c1 = compareVersions(v, lo), c2 = compareVersions(v, hi);
  return c1 !== null && c2 !== null && c1 >= 0 && c2 <= 0;
}

/**
 * 判定某 vite 版本的安全状态与修复目标。
 * @returns {{status:'vulnerable'|'safe'|'out-of-scope'|'unknown', vulnerable:boolean|null,
 *            target?:string, risk?:'low'|'medium'|'high', branch?:string, reason:string}}
 */
function resolveFix(current) {
  const p = parseCore(current);
  if (!p) return { status: 'unknown', vulnerable: null, reason: '无法解析版本号：' + current };
  for (const r of AFFECTED) {
    if (inRange(current, r.min, r.max)) {
      const fp = parseCore(r.fix);
      const risk = p.major !== fp.major ? 'high' : (p.minor !== fp.minor ? 'medium' : 'low');
      return {
        status: 'vulnerable', vulnerable: true,
        target: r.fix, branch: r.branch, risk,
        range: r.min + ' ~ ' + r.max,
        reason: '命中受影响区间 ' + r.min + ' ~ ' + r.max + '，官方修复版本 ' + r.fix,
      };
    }
  }
  if (compareVersions(current, '4.0.0') < 0) {
    return { status: 'out-of-scope', vulnerable: false, reason: 'Vite < 4.0.0，不在本公告影响范围（但版本过旧，建议另行评估）' };
  }
  return { status: 'safe', vulnerable: false, reason: '已是包含修复的安全版本' };
}

/** 精确替换 package.json 文本中的 vite 版本值，保留其余字节与缩进不变 */
function rewriteViteVersion(content, target) {
  const re = /("vite"\s*:\s*)"([^"]*)"/g;
  if (!re.test(content)) return { ok: false, reason: '未在 package.json 中找到 "vite" 版本声明' };
  re.lastIndex = 0;
  const out = content.replace(re, (m, prefix) => prefix + '"' + target + '"');
  return { ok: true, content: out };
}

/** 解析 "1,3,5" / "1-3" / "all" 为基于 1 的序号数组 */
function parseIndices(expr, total) {
  if (!expr) return [];
  const s = String(expr).trim().toLowerCase();
  if (s === 'all' || s === '*') return Array.from({ length: total }, (_, i) => i + 1);
  const out = new Set();
  for (const part of s.split(',')) {
    const seg = part.trim();
    if (!seg) continue;
    const range = seg.match(/^(\d+)\s*-\s*(\d+)$/);
    if (range) {
      const a = +range[1], b = +range[2];
      for (let i = Math.min(a, b); i <= Math.max(a, b); i++) if (i >= 1 && i <= total) out.add(i);
    } else if (/^\d+$/.test(seg)) {
      const n = +seg;
      if (n >= 1 && n <= total) out.add(n);
    }
  }
  return [...out].sort((a, b) => a - b);
}

// ---------------------------------------------------------------------------
// 扫描：发现项目、读取实际版本、评估暴露面
// ---------------------------------------------------------------------------
function findProjects(root, opts = {}) {
  const out = [];
  const maxDepth = opts.maxDepth == null ? 8 : opts.maxDepth;
  const rootAbs = path.resolve(root);
  function walk(dir, depth) {
    if (depth > maxDepth) return;
    let entries;
    try { entries = fs.readdirSync(dir, { withFileTypes: true }); } catch { return; }
    if (entries.some(e => e.isFile() && e.name === 'package.json')) out.push(dir);
    for (const e of entries) {
      if (!e.isDirectory() || SKIP_DIRS.has(e.name)) continue;
      walk(path.join(dir, e.name), depth + 1);
    }
  }
  walk(rootAbs, 0);
  return out;
}

function detectPackageManager(dir) {
  if (fs.existsSync(path.join(dir, 'pnpm-lock.yaml'))) return 'pnpm';
  if (fs.existsSync(path.join(dir, 'yarn.lock'))) return 'yarn';
  if (fs.existsSync(path.join(dir, 'bun.lockb')) || fs.existsSync(path.join(dir, 'bun.lock'))) return 'bun';
  if (fs.existsSync(path.join(dir, 'package-lock.json'))) return 'npm';
  return 'npm';
}

function readLockViteVersion(dir) {
  // package-lock.json (v1/v2/v3)
  const pl = path.join(dir, 'package-lock.json');
  if (fs.existsSync(pl)) {
    try {
      const j = JSON.parse(fs.readFileSync(pl, 'utf8'));
      let v = j.packages && j.packages['node_modules/vite'] && j.packages['node_modules/vite'].version;
      if (!v && j.dependencies && j.dependencies.vite) v = j.dependencies.vite.version;
      if (v) return { version: v, source: 'package-lock.json' };
    } catch { /* ignore */ }
  }
  // pnpm-lock.yaml：收集所有 vite 出现在 lock 中的版本，取最高
  const pn = path.join(dir, 'pnpm-lock.yaml');
  if (fs.existsSync(pn)) {
    try {
      const t = fs.readFileSync(pn, 'utf8');
      const vers = [];
      let m;
      const re = /(?:\/vite\/|vite@)(\d+\.\d+\.\d+[^:\s]*)/g;
      while ((m = re.exec(t))) vers.push(m[1]);
      if (vers.length) { vers.sort(compareVersions); return { version: vers[vers.length - 1], source: 'pnpm-lock.yaml' }; }
    } catch { /* ignore */ }
  }
  // yarn.lock：收集所有 vite@ 块下的 version，取最高
  const yl = path.join(dir, 'yarn.lock');
  if (fs.existsSync(yl)) {
    try {
      const t = fs.readFileSync(yl, 'utf8');
      const vers = [];
      let idx = 0;
      while ((idx = t.indexOf('vite@', idx)) !== -1) {
        const seg = t.slice(idx, idx + 300);
        const m = seg.match(/version\s+"?(\d+\.\d+\.\d+)/);
        if (m) vers.push(m[1]);
        idx += 5;
      }
      if (vers.length) { vers.sort(compareVersions); return { version: vers[vers.length - 1], source: 'yarn.lock' }; }
    } catch { /* ignore */ }
  }
  // bun.lockb 为二进制，跳过（会回落到 node_modules 或声明）
  return null;
}

function getInstalledVersion(dir, declared) {
  // 1) 实际安装的 node_modules/vite/package.json —— 最权威
  const p = path.join(dir, 'node_modules', 'vite', 'package.json');
  if (fs.existsSync(p)) {
    try {
      const v = JSON.parse(fs.readFileSync(p, 'utf8')).version;
      if (v) return { version: v, source: 'node_modules', approx: false };
    } catch { /* ignore */ }
  }
  // 2) lock 文件解析出的版本
  const lockVer = readLockViteVersion(dir);
  if (lockVer) return { version: lockVer.version, source: lockVer.source, approx: false };
  // 3) package.json 声明范围（近似，可能偏低）—— 显式标注 approx
  if (declared) {
    const pc = parseCore(declared);
    if (pc) return { version: declared, source: 'package.json(声明)', approx: true };
  }
  return { version: null, source: 'none', approx: false };
}

function checkExposure(dir, pkg) {
  const signals = [];
  const scripts = (pkg && pkg.scripts) || {};
  for (const [name, cmd] of Object.entries(scripts)) {
    if (/--host\s+0\.0\.0\.0/.test(cmd) || /HOST\s*=\s*['"]?0\.0\.0\.0/.test(cmd)) {
      signals.push('scripts.' + name + ' 使用 --host 0.0.0.0');
    }
  }
  const cfgs = ['vite.config.js', 'vite.config.ts', 'vite.config.mjs', 'vite.config.cjs', 'vite.config.mts', 'vite.config.cts'];
  for (const cfg of cfgs) {
    const p = path.join(dir, cfg);
    if (!fs.existsSync(p)) continue;
    try {
      const t = fs.readFileSync(p, 'utf8');
      const m = t.match(/host\s*:\s*['"`]([^'"`]+)['"`]/);
      if (m && /0\.0\.0\.0/.test(m[1])) signals.push(cfg + " 中 server.host = '" + m[1] + "'");
      if (/host\s*:\s*true\b/.test(t)) signals.push(cfg + ' 中 server.host = true');
    } catch { /* ignore */ }
  }
  const df = path.join(dir, 'Dockerfile');
  if (fs.existsSync(df)) {
    try {
      if (/--host\s+0\.0\.0\.0/.test(fs.readFileSync(df, 'utf8'))) signals.push('Dockerfile 使用 --host 0.0.0.0');
    } catch { /* ignore */ }
  }
  return { level: signals.length ? 'network-exposed' : 'not-detected', signals };
}

function inspectProject(dir) {
  const pkgPath = path.join(dir, 'package.json');
  let pkg, raw;
  try { raw = fs.readFileSync(pkgPath, 'utf8'); pkg = JSON.parse(raw); } catch { return null; }
  const deps = Object.assign({}, pkg.dependencies || {}, pkg.devDependencies || {}, pkg.optionalDependencies || {});
  const declared = deps.vite || null;
  if (!declared) return null; // 无 vite 依赖：不受该漏洞影响，跳过
  const isVue = !!(deps.vue || deps['@vitejs/plugin-vue'] || deps.nuxt || deps['@vitejs/plugin-vue-jsx']);
  const installed = getInstalledVersion(dir, declared);
  const verdict = installed.version
    ? resolveFix(installed.version)
    : { status: 'unknown', vulnerable: null, reason: '无法确定已安装的 vite 版本' };
  return {
    dir,
    name: pkg.name || path.basename(dir),
    isVue,
    declared,
    installedVersion: installed.version,
    versionSource: installed.source,
    approx: !!installed.approx,
    pm: detectPackageManager(dir),
    buildScript: (pkg.scripts && pkg.scripts.build) || null,
    exposure: checkExposure(dir, pkg),
    verdict,
  };
}

function scan(root, opts = {}) {
  const dirs = findProjects(root, opts);
  const projects = [];
  for (const d of dirs) {
    const p = inspectProject(d);
    if (p) projects.push(p);
  }
  const vulnerable = projects.filter(p => p.verdict.vulnerable === true);
  return {
    meta: {
      advisory: ADVISORY_ID,
      advisoryUrl: ADVISORY_URL,
      root: path.resolve(root),
      scannedAt: new Date().toISOString(),
      totals: {
        viteProjects: projects.length,
        vueProjects: projects.filter(p => p.isVue).length,
        vulnerable: vulnerable.length,
        safe: projects.filter(p => p.verdict.vulnerable === false).length,
        unknown: projects.filter(p => p.verdict.vulnerable === null).length,
        networkExposed: vulnerable.filter(p => p.exposure.level === 'network-exposed').length,
      },
    },
    projects,
  };
}

// ---------------------------------------------------------------------------
// 命令执行 / 备份 / 修复
// ---------------------------------------------------------------------------
function runCommand(cmd, args, cwd, opts = {}) {
  const r = spawnSync(cmd, args, {
    cwd, shell: true, encoding: 'utf8',
    timeout: opts.timeout || 300000,
    env: Object.assign({}, process.env, opts.env || {}),
    windowsHide: true,
  });
  return {
    ok: r.status === 0,
    status: r.status,
    stdout: (r.stdout || '').toString(),
    stderr: (r.stderr || '').toString(),
    error: r.error ? String(r.error.message || r.error) : null,
    timedOut: !!r.timedOut,
  };
}

function backupFiles(dir, files, backupRoot) {
  const stamp = new Date().toISOString().replace(/[:.]/g, '-');
  const safeName = path.basename(dir).replace(/[^\w.-]+/g, '_');
  const dest = path.join(backupRoot, safeName + '-' + stamp);
  fs.mkdirSync(dest, { recursive: true });
  const saved = [];
  for (const f of files) {
    const src = path.join(dir, f);
    if (fs.existsSync(src) && fs.statSync(src).isFile()) {
      fs.copyFileSync(src, path.join(dest, f));
      saved.push(f);
    }
  }
  return { dest, files: saved };
}

/** 尽力而为的 dev server 冒烟测试（不阻断修复，仅告警） */
function smokeTest(dir, pm, opts = {}) {
  const port = 4180 + Math.floor(Math.random() * 800);
  const runners = {
    npm: ['npx', 'vite'],
    pnpm: ['pnpm', 'exec', 'vite'],
    yarn: ['yarn', 'vite'],
    bun: ['bun', 'x', 'vite'],
  };
  const spec = runners[pm] || runners.npm;
  const cmd = spec[0];
  const args = spec.slice(1).concat(['--host', '127.0.0.1', '--port', String(port), '--strictPort']);
  let child;
  try {
    child = spawn(cmd, args, { cwd: dir, shell: true, windowsHide: true, stdio: 'ignore', detached: process.platform !== 'win32' });
  } catch (e) {
    return { ok: false, detail: '无法启动 dev server：' + e.message };
  }
  const sleep = ms => Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, ms);
  let ok = false, detail = '';
  try {
    sleep(Math.min(opts.smokeWait || 8000, 3000));
    for (let i = 0; i < 10; i++) {
      const probe = runCommand('curl', ['-s', '-o', 'NUL', '-w', '%{http_code}', '--max-time', '2', 'http://127.0.0.1:' + port + '/'], dir, { timeout: 5000 });
      const code = (probe.stdout || '').trim();
      if (/^2\d\d$|^3\d\d$/.test(code)) { ok = true; detail = 'dev server 在 ' + port + ' 返回 HTTP ' + code; break; }
      sleep(500);
    }
    if (!ok) detail = 'dev server 未在 ' + port + ' 响应（可能端口占用或启动较慢），请人工复核';
  } finally {
    try {
      if (process.platform === 'win32') runCommand('taskkill', ['/PID', String(child.pid), '/T', '/F'], dir, { timeout: 10000 });
      else process.kill(-child.pid, 'SIGTERM');
    } catch { /* ignore */ }
  }
  return { ok, detail };
}

function fixProject(project, opts = {}) {
  const dir = project.dir;
  const result = { dir, name: project.name, status: 'pending', steps: [], error: null };
  const target = project.verdict && project.verdict.target;
  if (!target) {
    result.status = 'skipped';
    result.error = '该项目无需修复，或无法确定修复目标版本';
    return result;
  }
  const pm = project.pm || detectPackageManager(dir);
  const lockFile = LOCK_FILE[pm];
  const backupRoot = opts.backupRoot || path.join(dir, '.vite-vuln-backup');
  const step = (name, ok, detail) => result.steps.push({ step: name, ok: !!ok, detail });
  let backup = null;
  let origPkg = null, pkgPath = null;

  try {
    pkgPath = path.join(dir, 'package.json');
    origPkg = fs.readFileSync(pkgPath, 'utf8');
    const rw = rewriteViteVersion(origPkg, target);
    if (!rw.ok) throw new Error(rw.reason);

    if (opts.dryRun) {
      result.status = 'dry-run';
      step('计划', true, '将 vite ' + (project.installedVersion || project.declared) + ' → ' + target +
        '；包管理器 ' + pm + '；升级风险 ' + (project.verdict.risk || 'n/a') + '。未写入任何文件。');
      return result;
    }

    // 1) 备份
    backup = backupFiles(dir, ['package.json', lockFile].filter(Boolean), backupRoot);
    step('备份', true, backup.dest + '（' + backup.files.join(', ') + '）');

    // 2) 仅改写 vite 版本
    fs.writeFileSync(pkgPath, rw.content, 'utf8');
    step('修改版本', true, 'vite → ' + target);

    // 3) 重装依赖（更新 lock 文件与 node_modules）
    const install = runCommand(pm, ['install'], dir, { timeout: opts.installTimeout || 300000 });
    if (!install.ok) throw new Error('依赖安装失败：' + (install.stderr || install.stdout || '').slice(-800));
    step('安装依赖', true, pm + ' install');

    // 4) 核对实际版本
    const installed = getInstalledVersion(dir, target);
    if (!installed.version || compareVersions(installed.version, target) < 0) {
      throw new Error('安装后 vite 版本不符合预期：期望 >= ' + target + '，实际 ' + (installed.version || '未知'));
    }
    step('版本校验', true, '实际安装 ' + installed.version + '（来源 ' + installed.source + '）');

    // 5) 构建验证
    if (opts.noBuild) {
      step('构建验证', true, '按 --no-build 跳过');
    } else {
      const b = runCommand(pm, ['run', 'build'], dir, { timeout: opts.buildTimeout || 300000 });
      if (!b.ok) throw new Error('构建失败：' + (b.stderr || b.stdout || '').slice(-1200));
      step('构建验证', true, pm + ' run build（build 脚本：' + (project.buildScript || '未定义') + '）');
    }

    // 6) 可选 dev 冒烟（告警级，不阻断）
    if (opts.smoke) {
      const s = smokeTest(dir, pm, opts);
      step('启动冒烟', s.ok, s.detail + (s.ok ? '' : '（告警，不阻断；请人工确认）'));
    }

    result.status = 'success';
    result.backup = backup.dest;
    result.target = target;
    return result;
  } catch (e) {
    result.error = String(e && e.message ? e.message : e);
    step('失败', false, result.error);
    // 回滚：恢复 package.json 与 lock 文件，并重装依赖恢复 node_modules
    try {
      if (origPkg !== null && pkgPath) {
        fs.writeFileSync(pkgPath, origPkg, 'utf8');
        if (backup && lockFile && backup.files.includes(lockFile)) {
          const bakLock = path.join(backup.dest, lockFile);
          if (fs.existsSync(bakLock)) fs.copyFileSync(bakLock, path.join(dir, lockFile));
        }
        const re = runCommand(pm, ['install'], dir, { timeout: opts.installTimeout || 300000 });
        step('回滚', re.ok, re.ok
          ? '已恢复 package.json 与 lock 文件并重装依赖，项目回到修复前状态'
          : ('回滚后重装依赖失败：' + (re.stderr || '').slice(-400)));
      }
    } catch (re) {
      step('回滚', false, String(re && re.message ? re.message : re));
    }
    result.status = 'failed';
    result.backup = backup ? backup.dest : null;
    return result;
  }
}

// ---------------------------------------------------------------------------
// 输出
// ---------------------------------------------------------------------------
function writeJson(file, data) {
  if (!file) return;
  const abs = path.resolve(file);
  fs.mkdirSync(path.dirname(abs), { recursive: true });
  fs.writeFileSync(abs, JSON.stringify(data, null, 2), 'utf8');
  console.log('JSON 报告已写入：' + abs);
}

function riskLabel(risk) {
  return { low: '低', medium: '中', high: '高' }[risk] || '—';
}

function printScan(report) {
  const t = report.meta.totals;
  console.log('\n=== Vite 漏洞扫描报告（' + ADVISORY_ID + '）===');
  console.log('扫描根目录：' + report.meta.root);
  console.log('时间：' + report.meta.scannedAt);
  console.log('统计：vite 项目 ' + t.viteProjects + '（Vue ' + t.vueProjects + '） | 受影响 ' + t.vulnerable +
    ' | 安全 ' + t.safe + ' | 未知 ' + t.unknown + ' | 暴露到网络 ' + t.networkExposed + '\n');
  if (!report.projects.length) {
    console.log('未发现任何依赖 vite 的项目。');
    return;
  }
  report.projects.forEach((p, i) => {
    const v = p.verdict;
    const tag = v.vulnerable === true ? '[受影响]' : (v.vulnerable === false ? '[安全]' : '[未知]');
    console.log((i + 1) + '. ' + tag + ' ' + p.name + (p.isVue ? ' (Vue)' : ''));
    console.log('   路径：' + p.dir);
    console.log('   版本：' + (p.installedVersion || '未知') + '（来源 ' + p.versionSource + (p.approx ? '，近似' : '') + '）' +
      ' | 声明：' + p.declared + ' | 包管理器：' + p.pm);
    console.log('   判定：' + v.reason + (v.target ? ' → 建议升级 ' + v.target + '（风险 ' + riskLabel(v.risk) + '）' : ''));
    if (p.exposure.level === 'network-exposed') {
      console.log('   ⚠ 满足利用条件（dev server 暴露到网络）：' + p.exposure.signals.join('；'));
    }
  });
  console.log('\n提示：仅监听 localhost 的 dev server 不满足利用条件；vite build 产物不受该漏洞直接影响。');
  console.log('官方公告：' + ADVISORY_URL);
}

function printFix(results) {
  console.log('\n=== 修复结果 ===');
  results.forEach(r => {
    console.log('- ' + r.name + '：' + r.status.toUpperCase() + ' — ' + r.dir);
    if (r.target) console.log('  目标版本：' + r.target);
    for (const s of r.steps) console.log('  [' + (s.ok ? 'OK' : 'FAIL') + '] ' + s.step + '：' + s.detail);
    if (r.error) console.log('  错误：' + r.error);
    if (r.backup) console.log('  备份目录：' + r.backup);
  });
  const ok = results.filter(r => r.status === 'success').length;
  const fail = results.filter(r => r.status === 'failed').length;
  console.log('\n汇总：成功 ' + ok + ' | 失败 ' + fail + ' | 其他 ' + (results.length - ok - fail));
  if (fail) console.log('注意：失败项目已自动回滚到修复前状态，请查看上方错误信息。');
}

// ---------------------------------------------------------------------------
// 交互选择
// ---------------------------------------------------------------------------
async function promptSelect(items) {
  if (!process.stdin.isTTY) return null; // 非交互环境（如 Agent 调用）不做阻塞等待
  const rl = readline.createInterface({ input: process.stdin, output: process.stdout });
  console.log('\n请选择要修复的项目（逗号分隔序号，如 1,3；直接回车取消）：');
  items.forEach((p, i) => console.log('  ' + (i + 1) + '. ' + p.name + '  ' + (p.installedVersion || '?') +
    ' → ' + p.verdict.target + ' [风险 ' + riskLabel(p.verdict.risk) + '] ' + p.dir));
  return new Promise(resolve => {
    rl.question('> ', ans => { rl.close(); resolve(parseIndices(ans, items.length)); });
  });
}

// ---------------------------------------------------------------------------
// 内置自检
// ---------------------------------------------------------------------------
function selftest() {
  const cases = [
    ['8.3.6', true, '8.3.7', 'low'],
    ['8.2.4', true, '8.2.5', 'low'],
    ['8.1.6', true, '8.1.7', 'low'],
    ['8.0.0', true, '8.1.7', 'medium'],
    ['7.3.7', true, '7.3.8', 'low'],
    ['7.0.2', true, '7.3.8', 'medium'],
    ['6.4.5', true, '6.4.6', 'low'],
    ['6.2.0', true, '6.4.6', 'medium'],
    ['5.4.10', true, '6.4.6', 'high'],
    ['4.5.0', true, '6.4.6', 'high'],
    ['8.3.7', false, null, null],
    ['8.2.5', false, null, null],
    ['7.3.8', false, null, null],
    ['6.4.6', false, null, null],
    ['3.2.0', false, null, null],
  ];
  let pass = 0, fail = 0;
  for (const [v, vulnerable, target, risk] of cases) {
    const r = resolveFix(v);
    const ok = r.vulnerable === vulnerable && (r.target || null) === target && (vulnerable ? r.risk === risk : true);
    if (ok) pass++; else { fail++; console.log('FAIL ' + v + ' → ' + JSON.stringify(r)); }
  }
  // rewriteViteVersion
  const rw = rewriteViteVersion('{\n  "devDependencies": {\n    "vite": "^5.4.10",\n    "vue": "^3.4.0"\n  }\n}', '6.4.6');
  if (rw.ok && rw.content.includes('"vite": "6.4.6"') && rw.content.includes('"vue": "^3.4.0"')) pass++;
  else { fail++; console.log('FAIL rewriteViteVersion: ' + JSON.stringify(rw)); }
  // parseIndices
  const pi = parseIndices('1,2-3', 5).join(',');
  if (pi === '1,2,3') pass++; else { fail++; console.log('FAIL parseIndices: ' + pi); }
  console.log('selftest：' + pass + ' 通过，' + fail + ' 失败');
  return fail === 0;
}

// ---------------------------------------------------------------------------
// CLI
// ---------------------------------------------------------------------------
function parseFlags(args) {
  const flags = { _: [] };
  for (let i = 0; i < args.length; i++) {
    const a = args[i];
    if (a.startsWith('--')) {
      const key = a.slice(2);
      const valFlag = ['json', 'select', 'project', 'backup-root', 'max-depth'].includes(key);
      if (valFlag && i + 1 < args.length) flags[key.replace(/-/g, '_')] = args[++i];
      else flags[key.replace(/-/g, '_')] = true;
    } else flags._.push(a);
  }
  return flags;
}

async function main(argv) {
  const [cmd, ...rest] = argv;
  const f = parseFlags(rest);
  if (!cmd || ['help', '-h', '--help'].includes(cmd)) {
    console.log('用法：');
    console.log('  scan   <dir> [--json <file>] [--max-depth N]');
    console.log('  fix    <dir> [--all | --select 1,3 | --project <path>] [--dry-run] [--no-build] [--smoke] [--backup-root <dir>] [--json <file>]');
    console.log('  verify <dir> [--json <file>]');
    console.log('  selftest');
    return;
  }
  if (cmd === 'selftest') { if (!selftest()) process.exitCode = 1; return; }

  const dir = f._[0];
  if (!dir || !fs.existsSync(dir)) { console.error('错误：请提供存在的目录路径。'); process.exitCode = 1; return; }

  if (cmd === 'scan' || cmd === 'verify') {
    const report = scan(dir, { maxDepth: f.max_depth ? +f.max_depth : 8 });
    printScan(report);
    writeJson(f.json, report);
    return;
  }

  if (cmd === 'fix') {
    const report = scan(dir, { maxDepth: f.max_depth ? +f.max_depth : 8 });
    const vulnerable = report.projects.filter(p => p.verdict.vulnerable === true);
    if (!vulnerable.length) { console.log('指定目录下没有发现受影响的 vite 项目，无需修复。'); return; }

    let chosen = [];
    if (f.all) {
      chosen = vulnerable;
    } else if (f.select) {
      chosen = parseIndices(f.select, vulnerable.length).map(n => vulnerable[n - 1]);
    } else if (f.project) {
      const wanted = String(f.project).split(',').map(s => path.resolve(s.trim()));
      chosen = vulnerable.filter(p => wanted.includes(path.resolve(p.dir)));
    } else {
      const idx = await promptSelect(vulnerable);
      if (idx && idx.length) chosen = idx.map(n => vulnerable[n - 1]);
      else { console.log('未选择任何项目，已取消修复。'); return; }
    }
    if (!chosen.length) { console.log('未匹配到可修复的项目，请检查 --select / --project 参数。'); return; }

    console.log('\n即将修复 ' + chosen.length + ' 个项目：');
    chosen.forEach(p => console.log('  - ' + p.name + '：' + (p.installedVersion || '?') + ' → ' + p.verdict.target + ' [风险 ' + riskLabel(p.verdict.risk) + ']'));

    const opts = {
      dryRun: !!f.dry_run, noBuild: !!f.no_build, smoke: !!f.smoke,
      backupRoot: f.backup_root ? path.resolve(f.backup_root) : undefined,
    };
    const results = chosen.map(p => fixProject(p, opts));
    printFix(results);
    writeJson(f.json, { advisory: ADVISORY_ID, fixedAt: new Date().toISOString(), options: opts, results });
    if (results.some(r => r.status === 'failed')) process.exitCode = 1;
    return;
  }

  console.error('未知命令：' + cmd);
  process.exitCode = 1;
}

module.exports = {
  ADVISORY_ID, AFFECTED, parseCore, compareVersions, inRange,
  resolveFix, rewriteViteVersion, parseIndices, findProjects,
  detectPackageManager, getInstalledVersion, inspectProject, scan, fixProject, selftest,
};

if (require.main === module) {
  main(process.argv.slice(2)).catch(e => { console.error('运行出错：' + (e && e.stack ? e.stack : e)); process.exit(1); });
}
