<#
.SYNOPSIS
    在 OpenSkills 仓库中新建一个技能骨架。

.DESCRIPTION
    创建 skills/<Id>/{SKILL.md, skill.json, references/, agents/} 并填充占位内容。
    已存在的目录不会被覆盖。

.PARAMETER Id
    技能 ID：小写字母、数字、短横线，2～40 字符。

.PARAMETER DisplayName
    中文显示名，2～8 字。

.PARAMETER Description
    触发描述：写清"做什么 + 什么时候用"。

.PARAMETER Force
    目录已存在时仍然重写骨架文件（默认拒绝）。

.EXAMPLE
    pwsh -File .\scripts\new-skill.ps1 -Id my-skill -DisplayName "我的技能" -Description "一句话说明什么时候用"
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$Id,

    [Parameter(Mandatory = $true)]
    [string]$DisplayName,

    [Parameter(Mandatory = $true)]
    [string]$Description,

    [string]$Version = "1.0.0",

    [switch]$Force
)

$ErrorActionPreference = 'Stop'

# 定位仓库根目录（脚本在 <repo>/scripts/ 下）
$repoRoot = Split-Path -Parent $PSScriptRoot
$skillsRoot = Join-Path $repoRoot 'skills'

if ($Id -notmatch '^[a-z0-9][a-z0-9-]{1,39}$') {
    throw "非法 skill id：'$Id'。要求小写字母 / 数字 / 短横线，2～40 字符，且不以短横线开头。"
}

$skillDir = Join-Path $skillsRoot $Id
if ((Test-Path -LiteralPath $skillDir) -and -not $Force) {
    throw "技能目录已存在：$skillDir。如需覆盖骨架请加 -Force。"
}

$refDir = Join-Path $skillDir 'references'
$agentDir = Join-Path $skillDir 'agents'
foreach ($d in @($skillDir, $refDir, $agentDir)) {
    if (-not (Test-Path -LiteralPath $d)) {
        New-Item -ItemType Directory -Path $d -Force | Out-Null
    }
}

$today = (Get-Date).ToString('yyyy-MM-dd')
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)

$skillMd = @"
---
name: $Id
display_name: "$DisplayName"
description: $Description
version: $Version
---

# $DisplayName

## 核心原则

- （3～5 条，决定所有后续取舍的原则）

## 工作流程

1. （第一步：判断输入类型）
2. （第二步：读取 references/ 中的对应资料）
3. （第三步：给出结论）
4. （第四步：按输出模板组装）

## 输入参数

| 参数 | 类型 | 必填 | 取值 / 说明 |
|---|---|---|---|
| `param_name` | 枚举 | 是 | `value_a` / `value_b` |

## 边界约束

- （输入冲突时如何取舍）
- （需求超出范围时如何回复）

## 输出模板

1. **（章节一）**：……
2. **（章节二）**：……

## 强制提示（必须随输出给出，不可省略）

- （版权 / 安全 / 免责提示）
"@

$skillJson = @"
{
  "id": "$Id",
  "display_name": "$DisplayName",
  "description": "$Description",
  "version": "$Version",
  "tags": [],
  "triggers": [],
  "entry": "SKILL.md",
  "references": [],
  "allow_implicit_invocation": true,
  "language": "zh-CN",
  "updated": "$today"
}
"@

$refStub = @"
# 参考文档

> 由 SKILL.md 引用的附属资料，按需拆分。
"@

$doubaoYaml = @"
interface:
  display_name: "$DisplayName"
  short_description: "$Description"
  default_prompt: "使用 `$$Id 帮我完成……"

policy:
  allow_implicit_invocation: true
  entry: "SKILL.md"
"@

[IO.File]::WriteAllText((Join-Path $skillDir 'SKILL.md'), $skillMd, $utf8NoBom)
[IO.File]::WriteAllText((Join-Path $skillDir 'skill.json'), $skillJson, $utf8NoBom)
[IO.File]::WriteAllText((Join-Path $refDir 'notes.md'), $refStub, $utf8NoBom)
[IO.File]::WriteAllText((Join-Path $agentDir 'doubao.yaml'), $doubaoYaml, $utf8NoBom)

Write-Output "已创建技能骨架：$skillDir"
Write-Output "下一步：补全 SKILL.md 正文与 skill.json，更新 README.md / AGENTS.md 索引，然后运行 validate-skills.ps1。"
