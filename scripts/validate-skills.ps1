<#
.SYNOPSIS
    校验 OpenSkills 仓库中所有技能的结构与元数据一致性。

.DESCRIPTION
    逐项检查：
      1. 技能目录命名为小写短横线格式
      2. 必含 SKILL.md / skill.json，且可解析
      3. SKILL.md frontmatter 的 name 等于目录名
      4. skill.json 的 id 等于目录名，必填字段非空
      5. display_name 在 SKILL.md / skill.json / agents/*.yaml 中一致
      6. skill.json.references 与 SKILL.md 正文提到的 references/*.md 真实存在
      7. CHANGELOG.md 若存在，须登记 skill.json.version 当前版本（缺失该文件仅警告，不阻断）

    有任何错误时退出码为 1。

.EXAMPLE
    pwsh -File .\scripts\validate-skills.ps1
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
$skillsRoot = Join-Path $repoRoot 'skills'

$errors = @()
$warnings = @()
$checked = 0

function Get-FrontMatter {
    param([string]$Path)
    $lines = @(Get-Content -LiteralPath $Path -Encoding UTF8)
    if ($lines.Count -lt 3 -or $lines[0].Trim() -ne '---') { return $null }
    $end = -1
    for ($i = 1; $i -lt $lines.Count; $i++) {
        if ($lines[$i].Trim() -eq '---') { $end = $i; break }
    }
    if ($end -lt 0) { return $null }

    $map = @{}
    for ($i = 1; $i -lt $end; $i++) {
        if ($lines[$i] -match '^\s*([A-Za-z_][A-Za-z0-9_-]*)\s*:\s*(.*)$') {
            $key = $matches[1]
            $val = $matches[2].Trim()
            if ($val -match '^"(.*)"$' -or $val -match "^'(.*)'$") { $val = $matches[1] }
            $map[$key] = $val
        }
    }
    return $map
}

if (-not (Test-Path -LiteralPath $skillsRoot)) {
    throw "未找到 skills 目录：$skillsRoot"
}

$skillDirs = @(Get-ChildItem -LiteralPath $skillsRoot -Directory -Force)

foreach ($dir in $skillDirs) {
    $checked++
    $id = $dir.Name
    $rel = "skills/$id"

    if ($id -notmatch '^[a-z0-9][a-z0-9-]{1,39}$') {
        $errors += "[$rel] 目录名不符合小写短横线规范"
    }

    $skillMdPath = Join-Path $dir.FullName 'SKILL.md'
    $skillJsonPath = Join-Path $dir.FullName 'skill.json'

    if (-not (Test-Path -LiteralPath $skillMdPath)) {
        $errors += "[$rel] 缺少 SKILL.md"
    }
    if (-not (Test-Path -LiteralPath $skillJsonPath)) {
        $errors += "[$rel] 缺少 skill.json"
    }
    if ((-not (Test-Path -LiteralPath $skillMdPath)) -or (-not (Test-Path -LiteralPath $skillJsonPath))) {
        continue
    }

    # --- frontmatter ---
    $fm = Get-FrontMatter -Path $skillMdPath
    if ($null -eq $fm) {
        $errors += "[$rel] SKILL.md 缺少合法的 YAML frontmatter（需以 --- 开头并以 --- 结束）"
    } else {
        foreach ($field in @('name', 'description')) {
            if ([string]::IsNullOrWhiteSpace($fm[$field])) {
                $errors += "[$rel] frontmatter 缺少必填字段：$field"
            }
        }
        if (-not [string]::IsNullOrWhiteSpace($fm['name']) -and $fm['name'] -ne $id) {
            $errors += "[$rel] frontmatter name='$($fm['name'])' 与目录名不一致"
        }
        if ([string]::IsNullOrWhiteSpace($fm['display_name'])) {
            $warnings += "[$rel] frontmatter 未提供 display_name"
        }
    }

    # --- skill.json ---
    $meta = $null
    try {
        $meta = Get-Content -LiteralPath $skillJsonPath -Raw -Encoding UTF8 | ConvertFrom-Json
    } catch {
        $errors += "[$rel] skill.json 解析失败：$($_.Exception.Message)"
    }

    if ($null -ne $meta) {
        foreach ($field in @('id', 'display_name', 'description', 'version')) {
            $val = $meta.$field
            if ([string]::IsNullOrWhiteSpace([string]$val)) {
                $errors += "[$rel] skill.json 缺少必填字段：$field"
            }
        }
        if (-not [string]::IsNullOrWhiteSpace([string]$meta.id) -and [string]$meta.id -ne $id) {
            $errors += "[$rel] skill.json id='$($meta.id)' 与目录名不一致"
        }
        if (-not [string]::IsNullOrWhiteSpace([string]$meta.version) -and [string]$meta.version -notmatch '^\d+\.\d+\.\d+$') {
            $warnings += "[$rel] skill.json version 不是 x.y.z 格式"
        }

        # display_name 一致性
        $displayNames = @()
        if ($null -ne $fm -and -not [string]::IsNullOrWhiteSpace($fm['display_name'])) {
            $displayNames += @{ Source = 'SKILL.md frontmatter'; Value = $fm['display_name'] }
        }
        if (-not [string]::IsNullOrWhiteSpace([string]$meta.display_name)) {
            $displayNames += @{ Source = 'skill.json'; Value = [string]$meta.display_name }
        }
        $agentFiles = @(Get-ChildItem -LiteralPath $dir.FullName -Filter '*.yaml' -Recurse -Force -ErrorAction SilentlyContinue)
        foreach ($yaml in $agentFiles) {
            $raw = Get-Content -LiteralPath $yaml.FullName -Raw -Encoding UTF8
            if ($raw -match 'display_name:\s*"([^"]+)"') {
                $displayNames += @{ Source = "agents/$($yaml.Name)"; Value = $matches[1] }
            }
        }
        $distinct = @($displayNames | ForEach-Object { $_.Value } | Sort-Object -Unique)
        if ($distinct.Count -gt 1) {
            $detail = ($displayNames | ForEach-Object { "$($_.Source)='$($_.Value)'" }) -join '；'
            $errors += "[$rel] display_name 不一致：$detail"
        }

        # references 存在性
        foreach ($r in @($meta.references)) {
            if ($null -eq $r -or [string]::IsNullOrWhiteSpace([string]$r)) { continue }
            $p = Join-Path $dir.FullName ([string]$r)
            if (-not (Test-Path -LiteralPath $p)) {
                $errors += "[$rel] skill.json 引用的文件不存在：$r"
            }
        }

        if ([string]::IsNullOrWhiteSpace([string]$meta.updated)) {
            $warnings += "[$rel] skill.json 缺少 updated 字段"
        }

        # CHANGELOG 增量校验：文件存在时，当前版本必须已登记；文件缺失仅提示不阻断
        $changelogPath = Join-Path $dir.FullName 'CHANGELOG.md'
        if (Test-Path -LiteralPath $changelogPath) {
            $changelogRaw = Get-Content -LiteralPath $changelogPath -Raw -Encoding UTF8
            $currentVersion = [string]$meta.version
            if (-not [string]::IsNullOrWhiteSpace($currentVersion) -and $changelogRaw -notmatch [regex]::Escape($currentVersion)) {
                $warnings += "[$rel] CHANGELOG.md 未登记当前版本 $currentVersion"
            }
        } elseif ([string]$meta.version -ne '1.0.0') {
            # 首版（1.0.0）允许暂无日志；升过版本却缺日志属历史欠账，提示但不阻断
            $warnings += "[$rel] 版本 $($meta.version) 缺 CHANGELOG.md（版本变更时必需，请补记）"
        }
    }

    # --- SKILL.md 正文提到的 references 文件 ---
    $rawMd = Get-Content -LiteralPath $skillMdPath -Raw -Encoding UTF8
    $mentioned = [regex]::Matches($rawMd, 'references/[A-Za-z0-9_\-\.]+\.md') | ForEach-Object { $_.Value } | Sort-Object -Unique
    foreach ($m in $mentioned) {
        $p = Join-Path $dir.FullName $m
        if (-not (Test-Path -LiteralPath $p)) {
            $errors += "[$rel] SKILL.md 引用了不存在的文件：$m"
        }
    }
    if ($null -ne $meta) {
        $declared = @($meta.references | ForEach-Object { [string]$_ })
        foreach ($m in $mentioned) {
            if ($declared -notcontains $m) {
                $warnings += "[$rel] SKILL.md 引用了 $m，但 skill.json.references 未登记"
            }
        }
    }
}

Write-Output "检查技能数：$checked"
if ($warnings.Count -gt 0) {
    Write-Output "警告 $($warnings.Count) 项："
    foreach ($w in $warnings) { Write-Output "  WARN  $w" }
}
if ($errors.Count -gt 0) {
    Write-Output "错误 $($errors.Count) 项："
    foreach ($e in $errors) { Write-Output "  FAIL  $e" }
    Write-Output "校验未通过。"
    exit 1
}

Write-Output "校验通过。"
exit 0
