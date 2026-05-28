<#
.SYNOPSIS
    Creates a new project folder under projects/YYYY-MM-DD_slug/ with the standard subdirectories
    and a populated project.json.

.PARAMETER Source
    Absolute or relative path to the source video file (.mp4, .mov, .MOV, .mkv).

.PARAMETER Slug
    Optional. URL-safe slug. If omitted, derived from the source filename.

.PARAMETER Mode
    'full' (default — full pipeline with motion graphics) or 'cut-only' (skip beats).

.PARAMETER Force
    Overwrite an existing project folder of the same name.

.EXAMPLE
    .\Initialize-VideoProject.ps1 -Source input\video.mp4 -Slug my-clip
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Source,
    [string]$Slug,
    [ValidateSet('full','cut-only')][string]$Mode = 'full',
    [switch]$Force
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

# ── 1. Resolve source ─────────────────────────────────────────────────────────
$srcAbs = Resolve-Path -LiteralPath $Source -ErrorAction Stop
if (-not (Test-Path -LiteralPath $srcAbs -PathType Leaf)) {
    Write-Error "Source file not found: $Source"
    exit 1
}

$srcInfo = Get-Item -LiteralPath $srcAbs

# ── 2. Slugify ────────────────────────────────────────────────────────────────
function ConvertTo-SafeSlug {
    param([string]$Text)
    # Strip diacritics
    $normalized = $Text.Normalize([Text.NormalizationForm]::FormD)
    $sb = [Text.StringBuilder]::new()
    foreach ($ch in $normalized.ToCharArray()) {
        $cat = [Globalization.CharUnicodeInfo]::GetUnicodeCategory($ch)
        if ($cat -ne [Globalization.UnicodeCategory]::NonSpacingMark) { [void]$sb.Append($ch) }
    }
    $cleaned = $sb.ToString().ToLowerInvariant()
    # Replace anything not [a-z0-9] with hyphen
    $cleaned = [Regex]::Replace($cleaned, '[^a-z0-9]+', '-')
    $cleaned = $cleaned.Trim('-')
    if (-not $cleaned) { $cleaned = 'video' }
    return $cleaned
}

if (-not $Slug) {
    $Slug = ConvertTo-SafeSlug ([IO.Path]::GetFileNameWithoutExtension($srcInfo.Name))
} else {
    $Slug = ConvertTo-SafeSlug $Slug
}

$date = Get-Date -Format 'yyyy-MM-dd'
$projectName = "${date}_${Slug}"
$projectDir = Join-Path $repoRoot "projects\$projectName"

# ── 3. Folder creation ────────────────────────────────────────────────────────
if (Test-Path $projectDir) {
    if (-not $Force) {
        Write-Error "Project folder already exists: $projectDir. Use -Force to overwrite."
        exit 1
    }
    Remove-Item -LiteralPath $projectDir -Recurse -Force
}

$subdirs = @(
    'source',
    'transcripts',
    'edit',
    'edit\segments',
    'compositions',
    'hyperframes',
    'overlays',
    'renders\draft',
    'renders\final',
    'verify',
    'logs',
    'cache'
)
foreach ($sd in $subdirs) {
    New-Item -ItemType Directory -Path (Join-Path $projectDir $sd) -Force | Out-Null
}

# ── 4. Copy source + hash ─────────────────────────────────────────────────────
$srcDest = Join-Path $projectDir "source\$($srcInfo.Name)"
Copy-Item -LiteralPath $srcAbs -Destination $srcDest -Force

$hash = (Get-FileHash -LiteralPath $srcDest -Algorithm SHA256).Hash.ToLowerInvariant()

# ── 5. Probe video metadata ───────────────────────────────────────────────────
$reportPath = Join-Path $repoRoot 'cache\env-report.json'
if (-not (Test-Path $reportPath)) {
    Write-Error "cache\env-report.json missing. Run Test-VideoEditorEnvironment.ps1 first."
    exit 1
}
$envReport = Get-Content $reportPath -Raw | ConvertFrom-Json
$ffprobe = $envReport.ffprobe_bin

function Invoke-FFprobe {
    param([string[]]$Arguments)
    $quoted = ($Arguments | ForEach-Object {
        if ($_ -match '\s|"') { '"' + ($_ -replace '"','""') + '"' } else { $_ }
    }) -join ' '
    $cmdLine = '"' + $ffprobe + '" ' + $quoted + ' 2>nul'
    $out = cmd /c $cmdLine
    return (($out | Out-String) -split "`r?`n" | Where-Object { $_.Trim() } | Select-Object -First 1)
}

$w        = [int](Invoke-FFprobe @('-v','quiet','-select_streams','v:0','-show_entries','stream=width','-of','default=nw=1:nk=1',$srcDest))
$h        = [int](Invoke-FFprobe @('-v','quiet','-select_streams','v:0','-show_entries','stream=height','-of','default=nw=1:nk=1',$srcDest))
$fpsRaw   = Invoke-FFprobe @('-v','quiet','-select_streams','v:0','-show_entries','stream=r_frame_rate','-of','default=nw=1:nk=1',$srcDest)
$durRaw   = Invoke-FFprobe @('-v','quiet','-show_entries','format=duration','-of','default=nw=1:nk=1',$srcDest)
$rotRaw   = Invoke-FFprobe @('-v','quiet','-select_streams','v:0','-show_entries','stream_tags=rotate:stream_side_data=rotation','-of','default=nw=1:nk=1',$srcDest)

# FPS as float (e.g. "60000/1001" -> 59.94). Use invariant culture to avoid Spanish-locale comma issues.
$fpsTrim = "$fpsRaw".Trim().TrimEnd(',')
$fps = if ($fpsTrim -match '^(\d+)/(\d+)$') {
    [math]::Round([int]$matches[1] / [int]$matches[2], 3)
} else {
    [double]::Parse($fpsTrim, [System.Globalization.CultureInfo]::InvariantCulture)
}

$durTrim = "$durRaw".Trim().TrimEnd(',')
$duration = [math]::Round([double]::Parse($durTrim, [System.Globalization.CultureInfo]::InvariantCulture), 3)

# Rotation: iPhone vertical .MOV often declares rotation:90
$rotation = 0
if ($rotRaw) {
    $rotMatch = [Regex]::Match($rotRaw, '-?\d+')
    if ($rotMatch.Success) { $rotation = [int]$rotMatch.Value }
}

# Effective dimensions after rotation
$effW = $w; $effH = $h
if (($rotation % 180) -ne 0) { $effW = $h; $effH = $w }

$ratio = [math]::Round($effW / $effH, 3)
$aspect = if     ($ratio -ge 1.700) { '16:9' }
          elseif ($ratio -ge 1.200) { '4:3'  }
          elseif ($ratio -ge 0.900) { '1:1'  }
          else                      { '9:16' }

# ── 6. Build project.json ─────────────────────────────────────────────────────
$project = [ordered]@{
    version    = 1
    slug       = $Slug
    name       = $projectName
    created_at = (Get-Date).ToString('o')
    source = [ordered]@{
        original_name = $srcInfo.Name
        path          = "source/$($srcInfo.Name)"
        absolute_path = $srcDest
        hash_sha256   = $hash
        size_bytes    = $srcInfo.Length
    }
    media = [ordered]@{
        width            = $w
        height           = $h
        effective_width  = $effW
        effective_height = $effH
        fps              = $fps
        duration         = $duration
        aspect           = $aspect
        rotation         = $rotation
    }
    mode = $Mode
    subtitles = [ordered]@{
        enabled = $false
        style   = $null  # full | karaoke | highlights | discrete
    }
    transcription = [ordered]@{
        provider       = $envReport.transcription_provider
        fallback_used  = $false
    }
    metrics = [ordered]@{
        api_cost_usd       = 0
        transcribe_seconds = 0
        cut_seconds        = 0
        render_seconds     = 0
        raw_duration       = $duration
        edited_duration    = $null
        final_duration     = $null
    }
    events = @(
        [ordered]@{
            ts      = (Get-Date).ToString('o')
            phase   = 'init'
            level   = 'info'
            message = "Project initialized from $($srcInfo.Name)"
        }
    )
    checklist = [ordered]@{
        duration_verified           = $false
        audio_present               = $false
        silences_reviewed           = $false
        overlays_present            = $false
        alpha_verified              = $false
        subtitles_synced_or_skipped = $false
        verify_frames_extracted     = $false
        codec_verified              = $false
        files_in_project_folder     = $true
        temp_paths_documented       = $false
    }
}

$jsonPath = Join-Path $projectDir 'project.json'
function Write-Utf8NoBom {
    param([string]$Path, [string]$Content)
    [System.IO.File]::WriteAllText($Path, $Content, [System.Text.UTF8Encoding]::new($false))
}

Write-Utf8NoBom -Path $jsonPath -Content ($project | ConvertTo-Json -Depth 8)

# ── 7. Empty beats_plan.json placeholder ──────────────────────────────────────
$beatsPlan = [ordered]@{
    version       = 1
    project_slug  = $Slug
    aspect_ratio  = $aspect
    total_beats   = 0
    generated_at  = $null
    beats         = @()
}
$beatsPath = Join-Path $projectDir 'beats_plan.json'
Write-Utf8NoBom -Path $beatsPath -Content ($beatsPlan | ConvertTo-Json -Depth 6)

# ── 8. notes.md stub ──────────────────────────────────────────────────────────
$notesPath = Join-Path $projectDir 'notes.md'
$notesContent = @"
# $projectName

Created: $(Get-Date -Format 'yyyy-MM-dd HH:mm')
Source: $($srcInfo.Name)
Mode:   $Mode
Media:  ${effW}x${effH} @ ${fps}fps, ${duration}s, $aspect (rotation: $rotation)

## Decisions
- (fill in as the pipeline runs)

## What worked
-

## What to improve
-
"@
Write-Utf8NoBom -Path $notesPath -Content $notesContent

# ── 9. Done ───────────────────────────────────────────────────────────────────
Write-Host ""
Write-Host "Project created: $projectDir" -ForegroundColor Green
Write-Host "  Slug:     $Slug"
Write-Host "  Mode:     $Mode"
Write-Host "  Media:    ${effW}x${effH} @ ${fps}fps, ${duration}s, $aspect"
Write-Host "  Rotation: $rotation"
Write-Host "  Hash:     $hash"
Write-Host ""

# Return path so the caller can chain
$projectDir
