<#
.SYNOPSIS
    Atomically reads, mutates, and writes back a project's project.json.

.PARAMETER Project
    Path to the project folder (containing project.json).

.PARAMETER Set
    Hashtable of dotted-path -> value updates. e.g. @{ 'mode'='cut-only'; 'subtitles.enabled'=$true }

.PARAMETER AppendEvent
    Hashtable describing a single event to append to events[]. Required keys: phase, message.
    Optional: level (default 'info'), ts (default now).

.PARAMETER Checklist
    Hashtable of checklist boolean updates. e.g. @{ 'duration_verified'=$true }

.EXAMPLE
    .\Update-ProjectState.ps1 -Project projects\2026-05-06_test -Set @{ 'subtitles.style'='karaoke' }

.EXAMPLE
    .\Update-ProjectState.ps1 -Project projects\2026-05-06_test -AppendEvent @{ phase='cut'; message='8 silences trimmed' }

.EXAMPLE
    .\Update-ProjectState.ps1 -Project projects\2026-05-06_test -Checklist @{ alpha_verified=$true; codec_verified=$true }
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Project,
    [hashtable]$Set,
    [hashtable]$AppendEvent,
    [hashtable]$Checklist
)

$ErrorActionPreference = 'Stop'

$projectDir = Resolve-Path -LiteralPath $Project -ErrorAction Stop
$jsonPath = Join-Path $projectDir 'project.json'
if (-not (Test-Path $jsonPath)) {
    Write-Error "project.json not found at $jsonPath"
    exit 1
}

# ── Read ──────────────────────────────────────────────────────────────────────
$raw = Get-Content -LiteralPath $jsonPath -Raw -Encoding utf8
$obj = $raw | ConvertFrom-Json

function Set-DottedPath {
    param([object]$Obj, [string]$Path, $Value)
    $parts = $Path -split '\.'
    $cur = $Obj
    for ($i = 0; $i -lt $parts.Count - 1; $i++) {
        $key = $parts[$i]
        if ($null -eq $cur.$key) {
            $cur | Add-Member -NotePropertyName $key -NotePropertyValue ([pscustomobject]@{}) -Force
        }
        $cur = $cur.$key
    }
    $leaf = $parts[-1]
    if ($cur.PSObject.Properties.Name -contains $leaf) {
        $cur.$leaf = $Value
    } else {
        $cur | Add-Member -NotePropertyName $leaf -NotePropertyValue $Value -Force
    }
}

# ── Apply -Set ────────────────────────────────────────────────────────────────
if ($Set) {
    foreach ($k in $Set.Keys) {
        Set-DottedPath -Obj $obj -Path $k -Value $Set[$k]
    }
}

# ── Apply -AppendEvent ────────────────────────────────────────────────────────
if ($AppendEvent) {
    if (-not $AppendEvent.ContainsKey('phase'))   { Write-Error "AppendEvent requires 'phase'."; exit 1 }
    if (-not $AppendEvent.ContainsKey('message')) { Write-Error "AppendEvent requires 'message'."; exit 1 }
    $evt = [ordered]@{
        ts      = if ($AppendEvent.ContainsKey('ts'))    { $AppendEvent['ts'] }    else { (Get-Date).ToString('o') }
        phase   = $AppendEvent['phase']
        level   = if ($AppendEvent.ContainsKey('level')) { $AppendEvent['level'] } else { 'info' }
        message = $AppendEvent['message']
    }
    if ($null -eq $obj.events) {
        $obj | Add-Member -NotePropertyName events -NotePropertyValue @() -Force
    }
    $newEvents = @($obj.events) + [pscustomobject]$evt
    $obj.events = $newEvents
}

# ── Apply -Checklist ──────────────────────────────────────────────────────────
if ($Checklist) {
    if ($null -eq $obj.checklist) {
        $obj | Add-Member -NotePropertyName checklist -NotePropertyValue ([pscustomobject]@{}) -Force
    }
    foreach ($k in $Checklist.Keys) {
        if ($obj.checklist.PSObject.Properties.Name -contains $k) {
            $obj.checklist.$k = [bool]$Checklist[$k]
        } else {
            $obj.checklist | Add-Member -NotePropertyName $k -NotePropertyValue ([bool]$Checklist[$k]) -Force
        }
    }
}

# ── Write atomically (.tmp + rename), UTF-8 without BOM ───────────────────────
$tmpPath = "$jsonPath.tmp"
$json = $obj | ConvertTo-Json -Depth 12
[System.IO.File]::WriteAllText($tmpPath, $json, [System.Text.UTF8Encoding]::new($false))
Move-Item -LiteralPath $tmpPath -Destination $jsonPath -Force

# ── Output the state path for chaining ────────────────────────────────────────
$jsonPath
