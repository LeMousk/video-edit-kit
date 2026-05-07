param(
  [Parameter(Mandatory = $true)]
  [string]$ProjectDir,

  [string]$Stage = "",
  [string]$Status = "",
  [string]$Message = "",

  [Parameter(ValueFromRemainingArguments = $true)]
  [string[]]$Set = @()
)

$ErrorActionPreference = "Stop"

function Set-NestedValue {
  param(
    [Parameter(Mandatory = $true)]$Object,
    [Parameter(Mandatory = $true)][string]$Path,
    $Value
  )

  $parts = $Path.Split(".")
  $cursor = $Object
  for ($i = 0; $i -lt $parts.Length - 1; $i++) {
    $part = $parts[$i]
    if (-not ($cursor.PSObject.Properties.Name -contains $part) -or $null -eq $cursor.$part) {
      $cursor | Add-Member -NotePropertyName $part -NotePropertyValue ([pscustomobject]@{}) -Force
    }
    $cursor = $cursor.$part
  }

  $leaf = $parts[-1]
  $cursor | Add-Member -NotePropertyName $leaf -NotePropertyValue $Value -Force
}

function Convert-Scalar {
  param([string]$Value)
  if ($Value -eq "true") { return $true }
  if ($Value -eq "false") { return $false }
  if ($Value -eq "null") { return $null }
  $number = 0.0
  if ([double]::TryParse($Value, [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$number)) {
    return $number
  }
  return $Value
}

$projectJsonPath = Join-Path $ProjectDir "project.json"
if (-not (Test-Path -LiteralPath $projectJsonPath)) {
  throw "project.json not found: $projectJsonPath"
}

$project = Get-Content -LiteralPath $projectJsonPath -Raw | ConvertFrom-Json

$setEntries = @()
foreach ($rawEntry in $Set) {
  $setEntries += ($rawEntry -split ";") | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
}

foreach ($entry in $setEntries) {
  $idx = $entry.IndexOf("=")
  if ($idx -lt 1) { throw "Invalid -Set entry '$entry'. Use path=value." }
  $path = $entry.Substring(0, $idx)
  $value = Convert-Scalar -Value $entry.Substring($idx + 1)
  Set-NestedValue -Object $project -Path $path -Value $value
}

if ($Stage -or $Status -or $Message) {
  $event = [pscustomobject]@{
    at = (Get-Date).ToString("o")
    stage = $Stage
    status = $Status
    message = $Message
  }
  $events = @($project.events)
  $events += $event
  $project.events = $events
}

$project | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath $projectJsonPath -Encoding UTF8
$project | ConvertTo-Json -Depth 20
