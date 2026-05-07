param(
  [Parameter(Mandatory = $true)]
  [string]$InputFile,

  [string]$NameHint = "",
  [string]$ProjectsRoot = "projects"
)

$ErrorActionPreference = "Stop"

function New-SafeSlug {
  param([string]$Text)

  if ([string]::IsNullOrWhiteSpace($Text)) {
    $Text = [IO.Path]::GetFileNameWithoutExtension($InputFile)
  }

  $normalized = $Text.Normalize([System.Text.NormalizationForm]::FormD)
  $builder = New-Object System.Text.StringBuilder
  foreach ($ch in $normalized.ToCharArray()) {
    $category = [System.Globalization.CharUnicodeInfo]::GetUnicodeCategory($ch)
    if ($category -ne [System.Globalization.UnicodeCategory]::NonSpacingMark) {
      [void]$builder.Append($ch)
    }
  }

  $slug = $builder.ToString().ToLowerInvariant()
  $slug = [regex]::Replace($slug, "[^a-z0-9]+", "-")
  $slug = $slug.Trim("-")
  if ([string]::IsNullOrWhiteSpace($slug)) { $slug = "video" }
  if ($slug.Length -gt 48) { $slug = $slug.Substring(0, 48).Trim("-") }
  return $slug
}

$resolvedInput = Resolve-Path -LiteralPath $InputFile
$date = Get-Date -Format "yyyy-MM-dd"
$slug = New-SafeSlug -Text $NameHint
$projectName = "${date}_${slug}"
$projectDir = Join-Path $ProjectsRoot $projectName
$counter = 2
while (Test-Path -LiteralPath $projectDir) {
  $projectName = "${date}_${slug}-${counter}"
  $projectDir = Join-Path $ProjectsRoot $projectName
  $counter++
}

$dirs = @(
  "source",
  "transcripts",
  "edit",
  "edit/segments",
  "compositions",
  "hyperframes",
  "overlays",
  "renders",
  "renders/draft",
  "renders/final",
  "verify",
  "logs",
  "cache"
)

foreach ($dir in $dirs) {
  New-Item -ItemType Directory -Force -Path (Join-Path $projectDir $dir) | Out-Null
}

$sourceName = Split-Path -Leaf $resolvedInput.Path
$sourceCopy = Join-Path $projectDir (Join-Path "source" $sourceName)
Copy-Item -LiteralPath $resolvedInput.Path -Destination $sourceCopy -Force

$hash = (Get-FileHash -LiteralPath $resolvedInput.Path -Algorithm SHA256).Hash.ToLowerInvariant()
$createdAt = (Get-Date).ToString("o")

$project = [ordered]@{
  id = $projectName
  created_at = $createdAt
  source = [ordered]@{
    input_file = $resolvedInput.Path
    project_copy = "source/$sourceName"
    hash = $hash
  }
  settings = [ordered]@{
    mode = "full"
    subtitles = [ordered]@{
      enabled = $false
      style = "none"
    }
    transcription_provider = "elevenlabs"
    openai_fallback_used = $false
  }
  media = [ordered]@{
    width = $null
    height = $null
    fps = $null
    duration = $null
    aspect = $null
  }
  paths = [ordered]@{
    raw_transcript = "transcripts/raw.json"
    clean_transcript = "transcripts/clean.json"
    edl = "edit/edl.json"
    beats_plan = "beats_plan.json"
    draft = "renders/draft/draft.mp4"
    final = "renders/final/final.mp4"
  }
  metrics = [ordered]@{
    api_cost_estimate_usd = 0
    transcription_seconds = 0
    cut_seconds = 0
    render_seconds = 0
    raw_duration = 0
    edited_duration = 0
    final_duration = 0
  }
  events = @(
    [ordered]@{
      at = $createdAt
      stage = "init"
      status = "completed"
      message = "Project folder created"
    }
  )
  checklist = [ordered]@{}
}

$projectJsonPath = Join-Path $projectDir "project.json"
$project | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $projectJsonPath -Encoding UTF8

$notes = @"
# $projectName

Created: $createdAt
Source: $sourceName

## Notes

- All project-specific files must stay inside this folder.
"@
$notes | Set-Content -LiteralPath (Join-Path $projectDir "notes.md") -Encoding UTF8

[ordered]@{
  project_id = $projectName
  project_dir = (Resolve-Path -LiteralPath $projectDir).Path
  source_copy = (Resolve-Path -LiteralPath $sourceCopy).Path
  project_json = (Resolve-Path -LiteralPath $projectJsonPath).Path
} | ConvertTo-Json -Depth 5
