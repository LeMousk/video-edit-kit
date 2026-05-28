param(
  [switch]$SkipInstall
)

$ErrorActionPreference = "Stop"
Set-Location -LiteralPath $PSScriptRoot

function Write-Step($Message) {
  Write-Host ""
  Write-Host "== $Message =="
}

function Get-ToolPath($Name) {
  $cmd = Get-Command $Name -ErrorAction SilentlyContinue
  if ($cmd) { return $cmd.Source }
  return $null
}

Write-Step "Preparing folders"
$dirs = @(
  "input",
  "output",
  "output/compositions",
  "projects",
  "styles",
  "brand/logo",
  "skills"
)
foreach ($dir in $dirs) {
  New-Item -ItemType Directory -Force -Path $dir | Out-Null
}

if (-not (Test-Path ".env") -and (Test-Path ".env.example")) {
  Copy-Item ".env.example" ".env"
  Write-Host "Created blank .env from .env.example"
}

Write-Step "Checking local tools"
$ffmpeg = Get-ToolPath "ffmpeg"
$ffprobe = Get-ToolPath "ffprobe"
$git = Get-ToolPath "git"
$node = Get-ToolPath "node"
$bun = Get-ToolPath "bun"
$python = Get-ToolPath "python"
if (-not $python) { $python = Get-ToolPath "python3" }

Write-Host "ffmpeg:  $ffmpeg"
Write-Host "ffprobe: $ffprobe"
Write-Host "git:     $git"
Write-Host "node:    $node"
Write-Host "bun:     $bun"
Write-Host "python:  $python"

if (-not $ffmpeg -or -not $ffprobe) {
  throw "Install FFmpeg/FFprobe and ensure both are available in PATH."
}

Write-Step "Testing ProRes 4444 alpha"
& ".\scripts\Test-VideoEditorEnvironment.ps1" | Out-Host

if ($SkipInstall) {
  Write-Host "Skipping dependency installation."
  exit 0
}

if (-not $git) { throw "git is required to clone video-use and hyperframes." }

Write-Step "Installing third-party skills"
if (-not (Test-Path "skills/video-use")) {
  git clone https://github.com/browser-use/video-use skills/video-use
}
if (-not (Test-Path "skills/hyperframes")) {
  git clone https://github.com/heygen-com/hyperframes skills/hyperframes
}

if ($bun) {
  Push-Location "skills/hyperframes"
  bun install
  Pop-Location
} elseif ($node) {
  Push-Location "skills/hyperframes"
  npm install
  Pop-Location
} else {
  Write-Warning "Node/Bun not found. Install Node 22+ and Bun before using HyperFrames."
}

# Apply hono SSR fix to HyperFrames Studio (avoids infinite load in Vite SSR)
$viteConfig = "skills/hyperframes/packages/studio/vite.config.ts"
if (Test-Path $viteConfig) {
  $vc = Get-Content $viteConfig -Raw
  if ($vc -notmatch "external.*hono") {
    Write-Step "Applying hono/Vite SSR fix"
    $vc = $vc -replace "plugins:\s*\[", "ssr: { external: ['hono'] },`n    plugins: ["
    [IO.File]::WriteAllText((Resolve-Path $viteConfig).Path, $vc, [Text.UTF8Encoding]::new($false))
    Write-Host "  [OK] hono SSR fix applied"
  }
}
if ($python -and (Test-Path "skills/video-use/requirements.txt")) {
  & $python -m pip install -r "skills/video-use/requirements.txt"
} else {
  Write-Warning "Python not found or VideoUse requirements missing."
}

Write-Step "Done"
Write-Host "Open this folder in Codex/Claude. First conversation should configure user preferences."
