param(
  [string]$ProjectDir = ""
)

$ErrorActionPreference = "Stop"

function Get-ToolPath {
  param([string]$Name)
  $cmd = Get-Command $Name -ErrorAction SilentlyContinue
  if ($cmd) { return $cmd.Source }
  return $null
}

$ffmpeg = Get-ToolPath "ffmpeg"
$ffprobe = Get-ToolPath "ffprobe"
$node = Get-ToolPath "node"
$bun = Get-ToolPath "bun"
$uv = Get-ToolPath "uv"

if (-not $ffmpeg) { throw "ffmpeg not found" }
if (-not $ffprobe) { throw "ffprobe not found" }

$testDir = if ($ProjectDir) { Join-Path $ProjectDir "logs" } else { $env:TEMP }
New-Item -ItemType Directory -Force -Path $testDir | Out-Null
$alphaPath = Join-Path $testDir "alpha_test.mov"

$oldErrorActionPreference = $ErrorActionPreference
$ErrorActionPreference = "Continue"
& $ffmpeg -f lavfi -i "color=black:s=64x64:d=1" -vf "format=yuva444p12le" -c:v prores_ks -profile:v 4 $alphaPath -y *> $null
$ffmpegExit = $LASTEXITCODE
$ErrorActionPreference = $oldErrorActionPreference
if ($ffmpegExit -ne 0) { throw "alpha test failed with ffmpeg exit code $ffmpegExit" }
$pixFmt = (& $ffprobe -v quiet -select_streams v:0 -show_entries stream=pix_fmt -of csv=p=0 $alphaPath).Trim()
Remove-Item -LiteralPath $alphaPath -ErrorAction SilentlyContinue

$envReport = [ordered]@{
  checked_at = (Get-Date).ToString("o")
  os = [Environment]::OSVersion.VersionString
  architecture = $env:PROCESSOR_ARCHITECTURE
  ffmpeg = $ffmpeg
  ffprobe = $ffprobe
  node = $node
  bun = $bun
  uv = $uv
  alpha_pix_fmt = $pixFmt
  alpha_ok = $pixFmt.StartsWith("yuva")
  hyperframes_installed = (Test-Path "skills/hyperframes/node_modules")
  video_use_installed = (Test-Path "skills/video-use")
}

if ($ProjectDir) {
  $out = Join-Path $ProjectDir "logs/environment.json"
  $envReport | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $out -Encoding UTF8
}

$envReport | ConvertTo-Json -Depth 5
