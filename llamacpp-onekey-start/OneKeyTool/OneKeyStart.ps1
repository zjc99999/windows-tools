# ============================================================
# OneKeyStart.ps1 - portable launcher for llama.cpp router mode
#
# Place this whole OneKeyTool folder inside any official llama.cpp
# directory, then edit config.ini. This script:
#   1. reads config.ini (models dir, port, models_max, ...)
#   2. runs build_presets.py to generate models.ini (in this folder)
#   3. starts <llama.cpp root>\llama-server.exe in router mode
#
# NOTE: This file MUST stay UTF-8 WITH BOM. Windows PowerShell 5.1
# misreads BOM-less UTF-8 as GBK and fails to parse it. The .bat adds
# the BOM-safe execution path automatically.
# ============================================================

$ErrorActionPreference = "Stop"
$ToolDir  = Split-Path -Parent $MyInvocation.MyCommand.Path
$LlamaDir = Split-Path -Parent $ToolDir
$Config   = Join-Path $ToolDir "config.ini"
$Builder  = Join-Path $ToolDir "build_presets.py"
$IniPath  = Join-Path $ToolDir "models.ini"
$ServerExe = Join-Path $LlamaDir "llama-server.exe"

# ---- read config.ini (key = value, # comments) ----
$cfg = @{}
if (Test-Path $Config) {
    foreach ($line in (Get-Content -LiteralPath $Config -Encoding UTF8)) {
        $line = $line.Trim()
        if ($line -and -not $line.StartsWith('#') -and $line -match '^([^=]+)=(.*)$') {
            $cfg[$Matches[1].Trim().ToLower()] = $Matches[2].Trim()
        }
    }
} else {
    Write-Host "WARN: config.ini not found in $ToolDir, using defaults." -ForegroundColor Yellow
}
$Port      = if ($cfg['port'])       { $cfg['port'] }       else { '8086' }
$ModelsMax = if ($cfg['models_max']) { $cfg['models_max'] } else { '1' }

if (-not (Test-Path $ServerExe)) { Write-Host "错误: 找不到 llama-server.exe: $ServerExe" -ForegroundColor Red; exit 1 }
if (-not (Test-Path $Builder))   { Write-Host "错误: 找不到 build_presets.py: $Builder" -ForegroundColor Red; exit 1 }

# ---- find Python ----
$Py = $null
foreach ($cand in @('python', 'py -3', "$env:LOCALAPPDATA\Programs\Python\python.exe")) {
    try {
        if ($cand -eq 'py -3') { $null = & py -3 -c "print(1)" 2>$null; if ($LASTEXITCODE -eq 0) { $Py = $cand; break } }
        elseif ($cand -like '*python.exe') { if (Test-Path $cand) { $Py = $cand; break } }
        else { $null = & python -c "print(1)" 2>$null; if ($LASTEXITCODE -eq 0) { $Py = $cand; break } }
    } catch {}
}
if (-not $Py) { Write-Host "错误: 找不到 Python，请把 Python 加入 PATH。" -ForegroundColor Red; exit 1 }

Write-Host "正在扫描模型并生成动态优化预设..." -ForegroundColor Cyan
Push-Location $ToolDir
try {
    if ($Py -eq 'py -3') { & py -3 $Builder }
    else { & $Py $Builder }
    if ($LASTEXITCODE -ne 0) { Write-Host "错误: 生成预设失败" -ForegroundColor Red; exit 1 }
} finally { Pop-Location }

Write-Host ""
Write-Host "=========================================================" -ForegroundColor DarkGray
Write-Host "一键启动完成：llama-server 路由模式" -ForegroundColor Green
Write-Host ("  服务地址 : http://127.0.0.1:{0}/v1  (OpenAI 兼容)" -f $Port) -ForegroundColor Yellow
Write-Host ("  模型列表 : http://127.0.0.1:{0}/models" -f $Port) -ForegroundColor Yellow
Write-Host ("  同时驻留 : {0} 个模型（按需加载，切换时自动卸载旧的）" -f $ModelsMax) -ForegroundColor Yellow
Write-Host "  关闭服务 : 在此窗口按 Ctrl+C" -ForegroundColor DarkGray
Write-Host "=========================================================" -ForegroundColor DarkGray
Write-Host ""

& $ServerExe --models-preset $IniPath --models-max $ModelsMax --host 127.0.0.1 --port $Port
