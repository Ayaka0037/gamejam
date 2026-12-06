#Requires -Version 5.1
<#
.SYNOPSIS
    《花园路 B1》一键双版本导出脚本（自动同时导出玩家版 + 开发者版）。

.DESCRIPTION
    本脚本调用本机 Godot 4.6 命令行（严格不使用 --headless），依次使用
    export_presets.cfg 中的两个预设：
      1. "Windows Desktop" -> d:\Gamejam\dist\花园路B1_可玩版\花园路B1.exe
      2. "Authoring"       -> d:\Gamejam\dist\花园路B1_开发者版\花园路B1_开发者版.exe
    确保每次导出都同时产出玩家版与带 `authoring` 特性的开发者版，绝不遗漏。
    导出完成后会自动复制 `运行说明.txt`，并默认在 `d:\Gamejam\dist\` 生成带日期戳的 ZIP 包。

.PARAMETER GodotPath
    可选。指定 Godot console 可执行文件路径；默认自动查找 D:\Software\Godot\4.6-stable\Godot_v4.6-stable_win64_console.exe。

.PARAMETER DateTag
    可选。ZIP 压缩包日期后缀，默认当天 yyyyMMdd。

.PARAMETER SkipZip
    可选。仅导出文件夹，不打包 ZIP。

.PARAMETER DryRun
    可选。仅校验 Godot、导出模板、工程与 export_presets.cfg 配置，不执行实际导出。

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File d:\Gamejam\export_all.ps1
    powershell -ExecutionPolicy Bypass -File d:\Gamejam\export_all.ps1 -DryRun
    powershell -ExecutionPolicy Bypass -File d:\Gamejam\export_all.ps1 -SkipZip
#>

[CmdletBinding()]
param(
    [string]$GodotPath = "",
    [string]$DateTag = (Get-Date -Format "yyyyMMdd"),
    [switch]$SkipZip,
    [switch]$DryRun
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

[Console]::InputEncoding = [System.Text.Encoding]::UTF8
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

$WorkspaceRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$ProjectDir    = Join-Path $WorkspaceRoot "gamejam"
$PresetsFile   = Join-Path $ProjectDir "export_presets.cfg"
$ReadmeFile    = Join-Path $ProjectDir "运行说明.txt"
$DistRoot      = Join-Path $WorkspaceRoot "dist"

$Targets = @(
    @{
        Label      = "玩家版"
        Preset     = "Windows Desktop"
        DirName    = "花园路B1_可玩版"
        ExeName    = "花园路B1.exe"
        ZipPrefix  = "花园路B1_可玩版"
    },
    @{
        Label      = "开发者版 (authoring)"
        Preset     = "Authoring"
        DirName    = "花园路B1_开发者版"
        ExeName    = "花园路B1_开发者版.exe"
        ZipPrefix  = "花园路B1_开发者版"
    }
)

function Resolve-GodotExecutable {
    param([string]$RequestedPath)

    $candidates = @()
    if (-not [string]::IsNullOrWhiteSpace($RequestedPath)) {
        $candidates += $RequestedPath
    }
    if (-not [string]::IsNullOrWhiteSpace($env:GODOT_BIN)) {
        $candidates += $env:GODOT_BIN
    }
    $candidates += @(
        "D:\Software\Godot\4.6-stable\Godot_v4.6-stable_win64_console.exe",
        "D:\Software\Godot\4.6-stable\Godot_v4.6-stable_win64.exe"
    )

    foreach ($candidate in $candidates) {
        if (-not [string]::IsNullOrWhiteSpace($candidate) -and (Test-Path -LiteralPath $candidate -PathType Leaf)) {
            return (Resolve-Path -LiteralPath $candidate).Path
        }
    }

    throw "未找到 Godot 4.6 可执行文件。请通过 -GodotPath 或环境变量 GODOT_BIN 指定路径。"
}

Write-Host "=== 《花园路 B1》双版本导出检查 ===" -ForegroundColor Cyan

if (-not (Test-Path -LiteralPath (Join-Path $ProjectDir "project.godot") -PathType Leaf)) {
    throw "未找到 Godot 工程文件: $(Join-Path $ProjectDir 'project.godot')"
}
if (-not (Test-Path -LiteralPath $PresetsFile -PathType Leaf)) {
    throw "未找到导出预设文件: $PresetsFile"
}

$GodotExe = Resolve-GodotExecutable -RequestedPath $GodotPath
$versionLines = @(& $GodotExe --version 2>&1)
if ($LASTEXITCODE -ne 0) {
    throw "调用 Godot --version 失败，退出码: $LASTEXITCODE"
}
$GodotVersion = ($versionLines | Where-Object { $_ -and $_.ToString().Trim() -ne "" } | Select-Object -First 1).ToString().Trim()
Write-Host "Godot 路径 : $GodotExe"
Write-Host "Godot 版本 : $GodotVersion"

$TemplateDir = Join-Path $env:APPDATA "Godot\export_templates\4.6.stable"
$ReleaseTemplate = Join-Path $TemplateDir "windows_release_x86_64.exe"
if (-not (Test-Path -LiteralPath $ReleaseTemplate -PathType Leaf)) {
    throw "缺少 Windows Release 导出模板: $ReleaseTemplate"
}
Write-Host "导出模板   : $ReleaseTemplate (已就绪)"

$PresetsContent = Get-Content -LiteralPath $PresetsFile -Raw -Encoding UTF8
if ($PresetsContent -notmatch 'name="Windows Desktop"') {
    throw "export_presets.cfg 缺少玩家版预设: Windows Desktop"
}
if ($PresetsContent -notmatch 'name="Authoring"') {
    throw "export_presets.cfg 缺少开发者版预设: Authoring"
}
if ($PresetsContent -notmatch 'custom_features="authoring"') {
    throw "export_presets.cfg 的 Authoring 预设缺少 custom_features=`"authoring`""
}
Write-Host "预设检查   : Windows Desktop (玩家版) + Authoring (custom_features=`"authoring`") 均正常"

if ($DryRun) {
    Write-Host "`n[DryRun] 校验全部通过，未执行实际导出。拟执行的命令如下（严格不带 --headless）：" -ForegroundColor Yellow
    foreach ($t in $Targets) {
        $outDir = Join-Path $DistRoot $t.DirName
        $outExe = Join-Path $outDir $t.ExeName
        Write-Host "  - [$($t.Label)] `"$GodotExe`" --path `"$ProjectDir`" --export-release `"$($t.Preset)`" `"$outExe`""
        if (-not $SkipZip) {
            $zipPath = Join-Path $DistRoot ("{0}_{1}.zip" -f $t.ZipPrefix, $DateTag)
            Write-Host "    ZIP -> $zipPath"
        }
    }
    exit 0
}

if (-not (Test-Path -LiteralPath $DistRoot)) {
    New-Item -ItemType Directory -Path $DistRoot -Force | Out-Null
}

$ExportStartTime = Get-Date

foreach ($t in $Targets) {
    $outDir = Join-Path $DistRoot $t.DirName
    $outExe = Join-Path $outDir $t.ExeName
    $outPck = [System.IO.Path]::ChangeExtension($outExe, ".pck")

    Write-Host "`n>>> 正在导出 [$($t.Label)] (预设: $($t.Preset)) ..." -ForegroundColor Cyan

    if (Test-Path -LiteralPath $outDir) {
        Remove-Item -LiteralPath $outDir -Recurse -Force
    }
    New-Item -ItemType Directory -Path $outDir -Force | Out-Null

    # 严格遵守项目规范：不使用 --headless
    $args = @(
        "--path", $ProjectDir,
        "--export-release", $t.Preset, $outExe
    )

    & $GodotExe @args
    $code = $LASTEXITCODE
    if ($code -ne 0) {
        throw "导出 [$($t.Label)] 失败，Godot 退出码: $code"
    }

    if (-not (Test-Path -LiteralPath $outExe -PathType Leaf)) {
        throw "导出 [$($t.Label)] 后未找到可执行文件: $outExe"
    }
    if (-not (Test-Path -LiteralPath $outPck -PathType Leaf)) {
        throw "导出 [$($t.Label)] 后未找到 PCK 文件: $outPck"
    }

    $exeInfo = Get-Item -LiteralPath $outExe
    $pckInfo = Get-Item -LiteralPath $outPck
    if ($exeInfo.Length -le 0 -or $pckInfo.Length -le 0) {
        throw "导出 [$($t.Label)] 产物大小为 0，导出异常。"
    }
    if ($pckInfo.LastWriteTime -lt $ExportStartTime.AddSeconds(-2)) {
        throw "导出 [$($t.Label)] 的 PCK 时间戳未更新，请检查导出日志。"
    }

    if (Test-Path -LiteralPath $ReadmeFile -PathType Leaf) {
        Copy-Item -LiteralPath $ReadmeFile -Destination (Join-Path $outDir "运行说明.txt") -Force
    }

    Write-Host ("    完成: {0} ({1:N2} MB) + {2} ({3:N2} MB)" -f `
        $exeInfo.Name, ($exeInfo.Length / 1MB), `
        $pckInfo.Name, ($pckInfo.Length / 1MB)) -ForegroundColor Green

    if (-not $SkipZip) {
        $zipPath = Join-Path $DistRoot ("{0}_{1}.zip" -f $t.ZipPrefix, $DateTag)
        if (Test-Path -LiteralPath $zipPath) {
            Remove-Item -LiteralPath $zipPath -Force
        }
        Compress-Archive -Path $outDir -DestinationPath $zipPath -CompressionLevel Optimal
        $zipInfo = Get-Item -LiteralPath $zipPath
        Write-Host ("    已打包 ZIP: {0} ({1:N2} MB)" -f $zipInfo.FullName, ($zipInfo.Length / 1MB)) -ForegroundColor Green
    }
}

Write-Host "`n=== 全部导出完成（玩家版 + 开发者版均已生成） ===" -ForegroundColor Green
