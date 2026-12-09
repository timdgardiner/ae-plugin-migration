<#
.SYNOPSIS
Copy third-party plug-ins, scripts and presets from one After Effects
installation to another (Windows). Only adds items the destination is missing;
never overwrites or deletes anything.

.DESCRIPTION
Compares the Plug-ins, Scripts and Presets folders inside "Support Files" of
two After Effects installations and lists everything the destination lacks.
Nothing is copied unless you add -Apply.

Installs are found by the year in their folder name under
C:\Program Files\Adobe. Beta builds, such as "Adobe After Effects (Beta)",
have no year, so pass them with -From PATH or -To PATH.

.PARAMETER From
Source installation: a year such as 2026, or a folder path.
Default: the second-newest installation found.

.PARAMETER To
Destination installation: a year such as 2027, or a folder path.
Default: the newest installation found.

.PARAMETER Apply
Perform the copy. Without it, the script only lists what would be copied.

.PARAMETER NoPresets
Skip the Presets folder.

.PARAMETER Exclude
Extra paths to skip, relative to the Support Files folder, for example
"Plug-ins\Effects\SomePlugin". Separate several with commas.

.EXAMPLE
.\ae-migration.ps1
Preview: copies from the second-newest installation to the newest.

.EXAMPLE
.\ae-migration.ps1 -Apply

.EXAMPLE
.\ae-migration.ps1 -From 2026 -To 2027 -Apply

.EXAMPLE
.\ae-migration.ps1 -From "C:\Program Files\Adobe\Adobe After Effects 2025" -To 2027
#>

[CmdletBinding()]
param(
  [string]$From = "",
  [string]$To = "",
  [switch]$Apply,
  [switch]$NoPresets,
  [string[]]$Exclude = @(),
  [string]$AppsDir = "",   # for testing; defaults to C:\Program Files\Adobe
  [switch]$Help
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = "Stop"

if ($Help) { Get-Help $PSCommandPath -Detailed; exit 0 }

if (-not $AppsDir) { $AppsDir = Join-Path $env:ProgramFiles "Adobe" }

$Areas = @("Plug-ins", "Scripts", "Presets")
if ($NoPresets) { $Areas = @("Plug-ins", "Scripts") }

# Folders that ship with After Effects itself. Adobe sometimes renames or drops
# files in these between versions, so old copies must not be carried forward.
$Excludes = @(
  "Plug-ins/(AdobePSL)"
  "Plug-ins/Cineware by Maxon"
  "Plug-ins/Extensions"
  "Plug-ins/Keyframe"
  "Plug-ins/Effects/mochaAE"
  "Scripts/(support)"
  "Scripts/(instructional)"
)
foreach ($e in $Exclude) {
  if ($e) { $Excludes += ($e -replace '\\', '/').Trim('/') }
}

# Relative paths are kept with "/" internally and shown with the native separator.
$Sep = [IO.Path]::DirectorySeparatorChar
function Show-Rel([string]$rel) { return $rel.Replace('/', [string]$Sep) }
function Join-Rel([string]$root, [string]$rel) { return Join-Path $root ($rel -replace '/', $Sep) }

# Bundles are copied whole and never merged into.
function Test-Bundle([string]$name) {
  return $name -match '\.(plugin|bundle|app|framework|aex|component)$'
}

# The folder that holds Plug-ins/Scripts/Presets for an install folder, or $null.
function Get-AeRoot([string]$dir) {
  if (Test-Path -LiteralPath (Join-Path $dir "Support Files\Plug-ins") -PathType Container) {
    return (Join-Path $dir "Support Files")
  }
  if (Test-Path -LiteralPath (Join-Path $dir "Plug-ins") -PathType Container) {
    return $dir.TrimEnd('\', '/')
  }
  return $null
}

function Get-Year([string]$name) {
  $m = [regex]::Match($name, '20\d{2}')
  if ($m.Success) { return [int]$m.Value }
  return $null
}

# --- Find installations --------------------------------------------------------
$Installs = @()
if (Test-Path -LiteralPath $AppsDir -PathType Container) {
  $Installs = @(
    Get-ChildItem -LiteralPath $AppsDir -Directory |
      Where-Object { $_.Name -like "Adobe After Effects*" } |
      ForEach-Object {
        $root = Get-AeRoot $_.FullName
        $year = Get-Year $_.Name
        if ($root -and $year) {
          [pscustomobject]@{ Year = $year; Path = $_.FullName; Root = $root }
        }
      } |
      Sort-Object Year
  )
}

function Resolve-Install([string]$v) {
  # A four-digit year is always looked up among the installations found.
  if ($v -match '^20\d{2}$') {
    $hit = @($Installs | Where-Object { $_.Year -eq [int]$v })
    if ($hit.Count -gt 0) { return $hit[0].Root }
    return $null
  }
  if (Test-Path -LiteralPath $v -PathType Container) {
    return Get-AeRoot (Resolve-Path -LiteralPath $v).ProviderPath
  }
  return $null
}

Write-Host "After Effects installations found:"
if ($Installs.Count -eq 0) { Write-Host "  (none in $AppsDir)" }
else { $Installs | ForEach-Object { Write-Host "  $($_.Path)" } }
Write-Host ""

$n = $Installs.Count
if ($From) { $Src = Resolve-Install $From } elseif ($n -ge 2) { $Src = $Installs[$n - 2].Root } else { $Src = $null }
if ($To)   { $Dst = Resolve-Install $To }   elseif ($n -ge 1) { $Dst = $Installs[$n - 1].Root } else { $Dst = $null }

if (-not $Src) { Write-Error "Couldn't find the source installation. Use -From YEAR (e.g. 2026) or -From PATH." -ErrorAction Continue; exit 1 }
if (-not $Dst) { Write-Error "Couldn't find the destination installation. Use -To YEAR (e.g. 2027) or -To PATH." -ErrorAction Continue; exit 1 }
if ($Src -eq $Dst) { Write-Error "Source and destination are the same folder." -ErrorAction Continue; exit 1 }

Write-Host "From: $Src"
Write-Host "To:   $Dst"
Write-Host ""

# --- Work out what's missing ----------------------------------------------------
$Missing = New-Object System.Collections.Generic.List[string]

function Test-Excluded([string]$rel) {
  foreach ($e in $Excludes) {
    if ($rel -eq $e -or $rel.StartsWith("$e/", [StringComparison]::OrdinalIgnoreCase)) { return $true }
  }
  return $false
}

function Test-ExcludedBelow([string]$rel) {
  foreach ($e in $Excludes) {
    if ($e.StartsWith("$rel/", [StringComparison]::OrdinalIgnoreCase)) { return $true }
  }
  return $false
}

function Test-RealDir($item) {
  return $item.PSIsContainer -and -not ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)
}

function Invoke-Walk([string]$rel) {  # $rel is a source folder; it may be missing from the destination
  foreach ($item in @(Get-ChildItem -LiteralPath (Join-Rel $Src $rel) -Force)) {
    $name = $item.Name
    if ($name -in @(".DS_Store", "Thumbs.db", "desktop.ini") -or $name.StartsWith("._")) { continue }
    $child = "$rel/$name"
    if (Test-Excluded $child) { continue }
    $isDir = Test-RealDir $item
    if (-not (Test-Path -LiteralPath (Join-Rel $Dst $child))) {
      # A missing folder is copied whole, unless something inside it is
      # excluded: then its contents are checked one by one instead.
      if ($isDir -and -not (Test-Bundle $name) -and (Test-ExcludedBelow $child)) { Invoke-Walk $child }
      else { $Missing.Add($child) }
    }
    elseif ($isDir -and -not (Test-Bundle $name)) {
      Invoke-Walk $child
    }
  }
}

foreach ($area in $Areas) {
  if (Test-Path -LiteralPath (Join-Path $Src $area) -PathType Container) { Invoke-Walk $area }
}

if ($Missing.Count -eq 0) {
  Write-Host "Nothing to copy: the destination already has everything."
  exit 0
}

Write-Host "Items to copy ($($Missing.Count)):"
$current = ""
foreach ($m in $Missing) {
  $top, $rest = $m -split '/', 2
  if ($top -ne $current) { Write-Host "  $top"; $current = $top }
  Write-Host "    $(Show-Rel $rest)"
}
Write-Host ""

if (-not $Apply) {
  Write-Host "Preview only. Run again with -Apply to copy these items."
  exit 0
}

# --- Copy -------------------------------------------------------------------------
if (Get-Process -Name "AfterFX" -ErrorAction SilentlyContinue) {
  Write-Error "After Effects is running. Quit it first, then run this again." -ErrorAction Continue
  exit 1
}

# Check the folder each item will land in, by trying to create a file there.
function Test-Writable([string]$dir) {
  while (-not (Test-Path -LiteralPath $dir)) { $dir = Split-Path -Parent $dir }
  $probe = Join-Path $dir (".ae-migration-" + [guid]::NewGuid().ToString("N"))
  try { [IO.File]::Create($probe).Dispose(); Remove-Item -LiteralPath $probe -Force; return $true }
  catch { return $false }
}

foreach ($m in $Missing) {
  if (-not (Test-Writable (Split-Path -Parent (Join-Rel $Dst $m)))) {
    Write-Error ("The destination is protected. Open PowerShell as administrator " +
      "(right-click it and choose 'Run as administrator'), then run this again.") -ErrorAction Continue
    exit 1
  }
}

$ok = 0; $failed = 0
foreach ($m in $Missing) {
  $s = Join-Rel $Src $m
  $d = Join-Rel $Dst $m
  try {
    $parent = Split-Path -Parent $d
    if (-not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
    Copy-Item -LiteralPath $s -Destination $d -Recurse -Force
    $ok++; Write-Host "  copied  $(Show-Rel $m)"
  }
  catch {
    $failed++; Write-Host "  FAILED  $(Show-Rel $m): $($_.Exception.Message)" -ForegroundColor Red
  }
}

Write-Host ""
Write-Host "Done: $ok copied, $failed failed."
Write-Host "Some plug-ins may need reinstalling or re-activating for the new version"
Write-Host "(for example Red Giant/Trapcode through the Maxon App)."
if ($failed -gt 0) { exit 1 }
exit 0
