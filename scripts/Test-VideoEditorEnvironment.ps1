<#
.SYNOPSIS
    Validates the video editor environment: FFmpeg/FFprobe, ProRes 4444 alpha, libass, transcription provider.

.DESCRIPTION
    Discovery order for binaries:
      1. $env:FFMPEG_BIN / $env:FFPROBE_BIN if set
      2. Get-Command ffmpeg / ffprobe (PATH)
      3. Common Windows install locations (winget, choco, manual D:\Tools)

    Writes a JSON env report to cache/env-report.json at the repo root.
    Exit 0 on success, non-zero on any blocking failure.

.NOTES
    No bash. No Homebrew. Windows-native.
#>

[CmdletBinding()]
param(
    [switch]$SkipHyperFramesCheck
)

$ErrorActionPreference = 'Stop'
function Find-RepoRoot {
    param([string]$Start)
    $d = $Start
    for ($i = 0; $i -lt 6; $i++) {
        if (Test-Path (Join-Path $d 'CLAUDE.md')) { return $d }
        $parent = Split-Path -Parent $d
        if (-not $parent -or $parent -eq $d) { break }
        $d = $parent
    }
    return (Split-Path -Parent $Start)
}
$repoRoot = Find-RepoRoot $PSScriptRoot
$cacheDir = Join-Path $repoRoot 'cache'
$reportPath = Join-Path $cacheDir 'env-report.json'

if (-not (Test-Path $cacheDir)) { New-Item -ItemType Directory -Path $cacheDir -Force | Out-Null }

$report = [ordered]@{
    timestamp = (Get-Date).ToString('o')
    platform  = "Windows $([System.Environment]::OSVersion.Version)"
    ffmpeg_bin  = $null
    ffprobe_bin = $null
    ffmpeg_version = $null
    libass_available = $false
    prores_4444_alpha = $false
    pix_fmt = $null
    transcription_provider = $null
    transcription_fallback_available = $false
    hyperframes_port_free = $true
    bun_available = $false
    chrome_bin = $null
    errors = @()
}

function Resolve-Bin {
    param([string]$EnvVarName, [string]$CommandName, [string[]]$Fallbacks)

    $envItem = Get-Item "env:$EnvVarName" -ErrorAction SilentlyContinue
    if ($envItem -and $envItem.Value -and (Test-Path $envItem.Value)) {
        return $envItem.Value
    }
    $cmd = Get-Command $CommandName -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    foreach ($p in $Fallbacks) {
        if ($p -and (Test-Path $p)) { return $p }
    }
    return $null
}

# ── 1. FFmpeg / FFprobe ───────────────────────────────────────────────────────
$report.ffmpeg_bin = Resolve-Bin 'FFMPEG_BIN' 'ffmpeg' @(
    'D:\Tools\ffmpeg\bin\ffmpeg.exe',
    'C:\Program Files\ffmpeg\bin\ffmpeg.exe',
    'C:\ffmpeg\bin\ffmpeg.exe'
)
$report.ffprobe_bin = Resolve-Bin 'FFPROBE_BIN' 'ffprobe' @(
    'D:\Tools\ffmpeg\bin\ffprobe.exe',
    'C:\Program Files\ffmpeg\bin\ffprobe.exe',
    'C:\ffmpeg\bin\ffprobe.exe'
)

if (-not $report.ffmpeg_bin -or -not $report.ffprobe_bin) {
    $report.errors += "FFmpeg/FFprobe not found. Install via 'winget install Gyan.FFmpeg' or download from gyan.dev and add to PATH."
    [System.IO.File]::WriteAllText($reportPath, ($report | ConvertTo-Json -Depth 6), [System.Text.UTF8Encoding]::new($false))
    Write-Error "FFmpeg/FFprobe not found. See cache\env-report.json for details."
    exit 1
}

# Helper: invoke a native exe via cmd /c and capture stdout+stderr without
# triggering PowerShell 5.1's NativeCommandError when stderr has output.
function Invoke-NativeCapture {
    param([string]$Exe, [string[]]$Arguments)
    $quotedArgs = ($Arguments | ForEach-Object {
        if ($_ -match '\s|"') { '"' + ($_ -replace '"','""') + '"' } else { $_ }
    }) -join ' '
    $cmdLine = '"' + $Exe + '" ' + $quotedArgs + ' 2>&1'
    $output = cmd /c $cmdLine
    return ($output | Out-String)
}

# Version (ffmpeg writes banner to stderr)
$verBanner = Invoke-NativeCapture -Exe $report.ffmpeg_bin -Arguments @('-version')
$firstLine = ($verBanner -split "`r?`n" | Where-Object { $_.Trim() })[0]
$report.ffmpeg_version = "$firstLine"

# libass detection
$filtersOut = Invoke-NativeCapture -Exe $report.ffmpeg_bin -Arguments @('-filters')
$report.libass_available = ($filtersOut -match '\bass\s+Render') -or ($filtersOut -match '(?m)^\s*\S+\s+ass\s')
if (-not $report.libass_available) {
    $report.errors += "ffmpeg lacks libass support. ASS/SSA subtitle rendering will fail. Use a Gyan full build."
}

# ── 2. ProRes 4444 alpha test ─────────────────────────────────────────────────
$alphaTest = Join-Path $env:TEMP 'alpha_test.mov'
if (Test-Path $alphaTest) { Remove-Item $alphaTest -Force }

$null = Invoke-NativeCapture -Exe $report.ffmpeg_bin -Arguments @(
    '-f','lavfi','-i','color=black:s=64x64:d=1',
    '-vf','format=yuva444p12le',
    '-c:v','prores_ks','-profile:v','4',
    '-y',$alphaTest
)

if (Test-Path $alphaTest) {
    $probeOut = Invoke-NativeCapture -Exe $report.ffprobe_bin -Arguments @(
        '-v','quiet','-select_streams','v:0',
        '-show_entries','stream=pix_fmt',
        '-of','csv=p=0',$alphaTest
    )
    $report.pix_fmt = $probeOut.Trim()
    $report.prores_4444_alpha = ($report.pix_fmt -eq 'yuva444p12le')
    Remove-Item $alphaTest -Force -ErrorAction SilentlyContinue
} else {
    $report.errors += "ProRes 4444 encode produced no output file. Check ffmpeg supports prores_ks."
}

if (-not $report.prores_4444_alpha) {
    $report.errors += "ProRes 4444 alpha test failed (got pix_fmt: '$($report.pix_fmt)'). Need yuva444p12le."
}

# ── 3. Transcription provider ─────────────────────────────────────────────────
$envFile = Join-Path $repoRoot '.env'
if (Test-Path $envFile) {
    $envContent = Get-Content $envFile -Raw
    $hasEleven = $envContent -match 'ELEVENLABS_API_KEY\s*=\s*\S+'
    $hasOpenAI = $envContent -match 'OPENAI_API_KEY\s*=\s*\S+'

    if ($hasEleven) {
        $report.transcription_provider = 'elevenlabs'
        $report.transcription_fallback_available = $hasOpenAI
    } elseif ($hasOpenAI) {
        $report.transcription_provider = 'openai'
        $report.transcription_fallback_available = $false
        $report.errors += "Only OpenAI configured. ElevenLabs is the preferred primary; consider adding ELEVENLABS_API_KEY."
    } else {
        $report.errors += "No transcription API key found in .env (need ELEVENLABS_API_KEY or OPENAI_API_KEY)."
    }
} else {
    $report.errors += ".env file missing. Copy .env.example and fill in API keys."
}

# ── 4. Bun and Chrome (HyperFrames prerequisites) ─────────────────────────────
$bun = Get-Command bun -ErrorAction SilentlyContinue
$report.bun_available = ($null -ne $bun)
if (-not $report.bun_available) {
    $report.errors += "bun not found. HyperFrames Studio requires bun. Install: 'powershell -c `"irm bun.sh/install.ps1 | iex`"'"
}

$report.chrome_bin = Resolve-Bin 'CHROME_BIN' 'chrome' @(
    'C:\Program Files\Google\Chrome\Application\chrome.exe',
    'C:\Program Files (x86)\Google\Chrome\Application\chrome.exe',
    "$env:LOCALAPPDATA\Google\Chrome\Application\chrome.exe"
)
if (-not $report.chrome_bin) {
    $report.errors += "Google Chrome not found. Required for Puppeteer beat capture."
}

# ── 5. HyperFrames port (5190) availability ───────────────────────────────────
if (-not $SkipHyperFramesCheck) {
    $portInUse = Get-NetTCPConnection -LocalPort 5190 -ErrorAction SilentlyContinue
    $report.hyperframes_port_free = ($null -eq $portInUse)
    if (-not $report.hyperframes_port_free) {
        $report.errors += "Port 5190 is already in use. Kill the process before starting HyperFrames."
    }
}

# ── 6. Write report ───────────────────────────────────────────────────────────
[System.IO.File]::WriteAllText($reportPath, ($report | ConvertTo-Json -Depth 6), [System.Text.UTF8Encoding]::new($false))

# ── 7. Summary to console ─────────────────────────────────────────────────────
Write-Host ""
Write-Host "=== Video Editor Environment Report ===" -ForegroundColor Cyan
Write-Host "FFmpeg:        $($report.ffmpeg_bin)"
Write-Host "FFprobe:       $($report.ffprobe_bin)"
Write-Host "Version:       $($report.ffmpeg_version)"
Write-Host "libass:        $($report.libass_available)"
Write-Host "ProRes 4444:   $($report.prores_4444_alpha) (pix_fmt: $($report.pix_fmt))"
Write-Host "Transcription: $($report.transcription_provider) (fallback: $($report.transcription_fallback_available))"
Write-Host "bun:           $($report.bun_available)"
Write-Host "Chrome:        $($report.chrome_bin)"
Write-Host "Port 5190:     free=$($report.hyperframes_port_free)"
Write-Host "Report saved:  $reportPath"
Write-Host ""

# Critical failures = exit non-zero. Blocking conditions are explicit.
$blocking = @()
if (-not $report.ffmpeg_bin -or -not $report.ffprobe_bin) {
    $blocking += "FFmpeg or FFprobe not found"
}
if (-not $report.prores_4444_alpha) {
    $blocking += "ProRes 4444 alpha not working (pix_fmt: '$($report.pix_fmt)')"
}
if (-not $report.transcription_provider) {
    $blocking += "No transcription API key configured"
}

if ($blocking.Count -gt 0) {
    Write-Host "BLOCKING ERRORS:" -ForegroundColor Red
    $blocking | ForEach-Object { Write-Host "  - $_" -ForegroundColor Red }
    if ($report.errors.Count -gt 0) {
        Write-Host "Other warnings:" -ForegroundColor Yellow
        $report.errors | ForEach-Object { Write-Host "  - $_" -ForegroundColor Yellow }
    }
    exit 1
}

if ($report.errors.Count -gt 0) {
    Write-Host "Warnings (non-blocking):" -ForegroundColor Yellow
    $report.errors | ForEach-Object { Write-Host "  - $_" -ForegroundColor Yellow }
}

Write-Host "Environment OK." -ForegroundColor Green
exit 0
