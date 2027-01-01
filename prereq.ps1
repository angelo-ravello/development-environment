#Requires -Version 5.1
<#
  PREREQUISITE step for Windows. Runs under the stock Windows PowerShell 5.1
  that ships with every Windows 11 install - nothing else is guaranteed to
  exist yet on a brand new machine.

  Its ONLY job is to get PowerShell 7 (pwsh) installed. It does NOT run the
  tool installs: when it finishes, open a NEW terminal (so the updated PATH
  is picked up) and run main.ps1 - `pwsh ./main.ps1` for the interactive
  menu, or `pwsh ./main.ps1 -All` for everything. main.ps1 assumes pwsh7
  and is the single script (shared with Linux) that installs the tools,
  with no external orchestration tool involved.

  Lives at the repo root, so the repo root is simply this script's own
  directory.

  This script is intentionally self-contained (it does NOT dot-source
  common.ps1) because common.ps1 is written for pwsh7 - it uses the
  $IsWindows/$IsLinux automatic variables, which do not exist under Windows
  PowerShell 5.1 and would silently break the OS branching in every helper
  function. Duplicating this one small "download+extract pwsh7" block (and
  a matching small Write-Log) here is the one deliberate piece of
  duplication in this repo; everything past this point lives in exactly
  one place.
#>

$ErrorActionPreference = "Stop"

# Same "[yyyy-MM-dd HH:mm:ss.fff] [LEVEL] [tag] message" format (and same
# WARN=yellow/ERROR=red coloring) every other script in this repo uses
# (lib/common.ps1's Write-Log) - duplicated here in its own tiny form
# since this script can't dot-source common.ps1 (see the header comment
# above for why). Ternary/?? aren't available here (Windows PowerShell 5.1,
# not pwsh7), which is why this stays if/else instead of matching
# Write-Log's exact syntax.
function Write-Log {
  param(
    [Parameter(Mandatory)][string]$Message,
    [ValidateSet("INFO", "WARN", "ERROR")][string]$Level = "INFO"
  )
  $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss.fff"
  $line = "[$timestamp] [$($Level.PadRight(5))] [prereq] $Message"
  if ($Level -eq "WARN") {
    Write-Host $line -ForegroundColor Yellow
  } elseif ($Level -eq "ERROR") {
    Write-Host $line -ForegroundColor Red
  } else {
    Write-Host $line
  }
}

Write-Log "Running under Windows PowerShell $($PSVersionTable.PSVersion) (this is expected - pwsh7 is not installed yet)"

$RepoRoot = $PSScriptRoot
Write-Log "Dotfiles repo: $RepoRoot"

# --- Step 0a: remove Mark of the Web from every script in the repo ---------
# A repo downloaded as a zip (or copied from another machine) has a
# Zone.Identifier alternate stream on each file, and RemoteSigned - set in
# step 6 below - refuses to run such unsigned scripts: the later
# `pwsh ./main.ps1` would be rejected. Unblock-File deletes that stream.
# No admin needed, it only touches files the current user owns.
$ps1Files = @(Get-ChildItem -LiteralPath $RepoRoot -Recurse -Force -File -Filter *.ps1 |
    Where-Object { $_.FullName -notmatch '[\\/]\.git[\\/]' })
$blockedCount = 0
foreach ($f in $ps1Files) {
  try {
    $zone = Get-Item -LiteralPath $f.FullName -Stream Zone.Identifier -ErrorAction SilentlyContinue
    if ($zone) {
      $blockedCount++
      Unblock-File -LiteralPath $f.FullName
    }
  } catch { Write-Log -Level WARN "Could not unblock $($f.FullName): $($_.Exception.Message)" }
}
Write-Log "Unblocked $blockedCount of $($ps1Files.Count) .ps1 file(s) that carried Mark of the Web (Zone.Identifier)"

# --- Step 0b: application.properties - interactive configuration ------------
# Same files main.ps1 reads later via Get-AppConfig - parsed by hand here
# since the common.ps1 helper is pwsh7-only and pwsh7 does not exist yet.
#
# Keys use a "<SECTION>__<KEY>" form; this script reads/asks only the WINDOWS__
# section (DOWNLOADS_DIR, INSTALL_DIR, BACKUP_DIR) plus GIT__NAME/GIT__EMAIL/GIT__SSL_VERIFY and JAVA__VERSIONS/JAVA__DEFAULT.
# ALL EIGHT are required (non-empty) - main.ps1 refuses to run otherwise. Two more
# keys, JAVA__LOCAL_PATHS and MAVEN__LOCAL_PATH, are OPTIONAL (may be empty or absent).
# When non-empty each path must exist and hold bin/java(.exe) / bin/mvn(.cmd); no
# versions are detected here (java/install.ps1 and maven/install.ps1 do that).
# A third optional key, FOLDER__SHORTCUTS, only has its path SHAPES validated here
# (absolute Windows path or "~"); yazi/install.ps1 skips folders that don't exist.
# Two more optional keys pin tool versions: RUST__VERSION (an exact x.y.z) and
# NODE__VERSION (an exact x.y.z, e.g. 26.15.1); empty = latest Rust / Node LTS.
# Each path is an absolute Windows path (e.g. "D:\tools\download") or a
# relative fragment joined with %USERPROFILE% - see
# defaults.properties for the full explanation.
#
# Two layers: defaults.properties (tracked, every key's default) and
# application.properties (per machine, gitignored, only overrides). A key
# PRESENT in application.properties wins, even when empty.
# Interactive session (a real console, stdin not redirected):
#   - any key whose EFFECTIVE value is missing/empty/invalid is asked first
#     (on a new machine that is normally just the git identity);
#   - then every effective setting is shown, marked "default" or "override",
#     with "Use these settings? [Y/n/e]" (e = edit: every key is asked, the
#     current values as defaults). Saving rewrites application.properties
#     with only the git identity and the values that differ from
#     defaults.properties; other-OS/unknown keys are dropped (announced first).
# Non-interactive: no prompts - a missing application.properties is created
# with an empty git identity, an existing one is left untouched (WARN if it
# has other-OS/unknown keys), and the script FAILS listing the keys whose
# effective value is still missing or invalid.
# Test hook: DEVENV_FORCE_INTERACTIVE=1 forces the interactive path even
# with piped stdin (used to script answers in tests).
$PathKeys = @("WINDOWS__DOWNLOADS_DIR", "WINDOWS__INSTALL_DIR", "WINDOWS__BACKUP_DIR")
$JavaKeys = @("JAVA__VERSIONS", "JAVA__DEFAULT")
$RequiredKeys = $PathKeys + @("GIT__NAME", "GIT__EMAIL", "GIT__SSL_VERIFY") + $JavaKeys
# The ONLY keys allowed to be empty/absent: local JDK homes (";"-separated), a
# local Maven home (empty = download them with mise instead) and FOLDER__SHORTCUTS
# (";"-separated folders for yazi's "g 1".."g 9"; empty = no shortcuts).
# RUST__VERSION / NODE__VERSION are optional version pins (empty = latest / LTS);
# RUST__TARGETS optional extra rustup targets (comma-separated, empty = none);
# RUST__BUILD_TOOLS auto | msvc | gnu (empty = auto).
$OptionalKeys = @("JAVA__LOCAL_PATHS", "MAVEN__LOCAL_PATH", "RUST__VERSION", "RUST__TARGETS", "RUST__BUILD_TOOLS", "NODE__VERSION", "FOLDER__SHORTCUTS")
$ToolPinKeys = @("RUST__VERSION", "RUST__TARGETS", "RUST__BUILD_TOOLS", "NODE__VERSION")

# Returns an error message for a non-empty, malformed version pin, else $null.
function Get-ToolVersionError {
  param([string]$Key, [string]$Value)
  $v = ([string]$Value).Trim()
  if ((Test-InstallKey -Key $Key) -and $v -notmatch '^(?i:true|false)$') { return "'$v' must be true or false" }
  if (-not $v) { return $null }
  if ($Key -eq "RUST__VERSION" -and $v -notmatch '^[0-9]+\.[0-9]+\.[0-9]+$') { return "'$v' must be an exact Rust version like 1.101.0, or empty" }
  if ($Key -eq "NODE__VERSION" -and $v -notmatch '^[0-9]+\.[0-9]+\.[0-9]+$') { return "'$v' must be an exact Node.js version like 26.15.1, or empty" }
  if ((Test-VersionPinKey -Key $Key) -and $v -notmatch '^[0-9A-Za-z][0-9A-Za-z._+-]*$') { return "'$v' must be a version like 1.2.3, or empty (= latest)" }
  if ($Key -eq "RUST__BUILD_TOOLS" -and $v -notmatch '^(?i:auto|msvc|gnu)$') { return "'$v' must be auto, msvc or gnu, or empty (= auto)" }
  if ($Key -eq "RUST__TARGETS" -and $v -notmatch '^[a-z0-9_.-]+(\s*,\s*[a-z0-9_.-]+)*$') { return "'$v' must be comma-separated rustup targets like aarch64-linux-android,x86_64-linux-android, or empty" }
  return $null
}
# Tool version pins (<TOOL>__VERSION, <TOOL>__<PART>_VERSION): every one
# defaults.properties has - optional (empty = latest), validated, kept when
# saving, but not asked by "e" (edit them in application.properties by hand).
# RUST__VERSION / NODE__VERSION are named like pins but have their own rules
# (copy of lib/common.ps1's Test-VersionPinKey).
function Test-VersionPinKey {
  param([string]$Key)
  return ($Key -cmatch '^[A-Z0-9_]+__([A-Z0-9_]*_)?VERSION$') -and (@("RUST__VERSION", "NODE__VERSION") -notcontains $Key)
}
# Install switches (<TOOL>__INSTALL = true/false): every one defaults.properties
# has - required true/false, validated, kept when saving, not asked by "e"
# (copy of lib/common.ps1's Test-InstallKey).
function Test-InstallKey {
  param([string]$Key)
  return ($Key -cmatch '^[A-Z0-9_]+__INSTALL$')
}
$VersionKeys = @()
$InstallKeys = @()
$DefaultKeyOrder = @()
$defaultsFileForKeys = Join-Path $PSScriptRoot "defaults.properties"
if (Test-Path -LiteralPath $defaultsFileForKeys) {
  $DefaultKeyOrder = @(Get-Content -LiteralPath $defaultsFileForKeys | ForEach-Object { if ($_ -match '^\s*([A-Za-z0-9_]+__[A-Za-z0-9_]+)\s*=') { $Matches[1] } } | Select-Object -Unique)
  $VersionKeys = @($DefaultKeyOrder | Where-Object { Test-VersionPinKey -Key $_ })
  $InstallKeys = @($DefaultKeyOrder | Where-Object { Test-InstallKey -Key $_ })
}
$OptionalKeys = $OptionalKeys + $VersionKeys + $InstallKeys
$ToolPinKeys = $ToolPinKeys + $VersionKeys + $InstallKeys
# In defaults.properties order (grouped by tool), then any other known key.
$knownSet = $RequiredKeys + $OptionalKeys
$KnownKeys = @($DefaultKeyOrder | Where-Object { $knownSet -contains $_ }) + @($knownSet | Where-Object { $DefaultKeyOrder -notcontains $_ })
$EditKeys = @($KnownKeys | Where-Object { ($VersionKeys -notcontains $_) -and ($InstallKeys -notcontains $_) })

# Parses a JAVA__VERSIONS value ("8, 11,17") into a sorted, de-duplicated
# int[]; $null when empty or when any entry is not a positive integer.
function Get-JavaVersionList {
  param([string]$Value)
  if ([string]::IsNullOrWhiteSpace($Value)) { return $null }
  $list = @()
  foreach ($part in ($Value -split ',')) {
    $p = $part.Trim()
    if ($p -notmatch '^[1-9][0-9]{0,3}$') { return $null }
    $list += [int]$p
  }
  return [int[]]@($list | Sort-Object -Unique)
}

# Error message for an OPTIONAL local-path value ($Exe = "java.exe" / "mvn.cmd"),
# or $null when it is empty or every ";"-separated path is an existing absolute
# Windows path holding bin\$Exe. Versions are NOT detected here (java/install.ps1 does).
function Get-LocalPathListError {
  param([string]$Value, [string]$Exe)
  foreach ($part in ($Value -split ';')) {
    $p = $part.Trim().Trim('"').Trim()
    if (-not $p) { continue }
    if ($p -match '^/') { return "'$p' looks like a Linux absolute path. Use a Windows path (e.g. C:\developmentApps\...)." }
    if (-not (($p -match '^[A-Za-z]:[\\/]') -or ($p -match '^\\\\'))) { return "'$p' must be an absolute Windows path (X:\... or \\server\share)." }
    if (-not (Test-Path -LiteralPath $p -PathType Container)) { return "'$p' does not exist or is not a folder." }
    if (-not (Test-Path -LiteralPath (Join-Path $p (Join-Path "bin" $Exe)) -PathType Leaf)) { return "'$p' has no bin\$Exe - it is not a valid home." }
  }
  return $null
}

# Error message for an OPTIONAL FOLDER__SHORTCUTS value, or $null when it is empty
# or every ";"-separated entry is "~", "~/..." or an absolute Windows path
# (X:\... or \\server\share). Existence is NOT checked.
function Get-ShortcutListError {
  param([string]$Value)
  foreach ($part in ($Value -split ';')) {
    $p = $part.Trim().Trim('"').Trim()
    if (-not $p) { continue }
    if ($p -match '^~([\\/]|$)') { continue }
    if (($p -match '^[A-Za-z]:[\\/]') -or ($p -match '^\\\\')) { continue }
    if ($p -match '^/') { return "'$p' looks like a Linux absolute path. Use a Windows path (e.g. D:\projects) or start with ~." }
    return "'$p' must be an absolute Windows path (X:\... or \\server\share) or start with ~ (your home folder)."
  }
  return $null
}

function Test-InteractiveSession {
  if ($env:DEVENV_FORCE_INTERACTIVE -eq "1") { return $true }
  return ([Environment]::UserInteractive -and -not [Console]::IsInputRedirected)
}

# Returns an error message when $Value is not a valid Windows path shape
# (relative fragment, X:\ / X:/ drive path or \\server\share), else $null.
function Get-WindowsPathShapeError {
  param([string]$Value)
  if (($Value -match '^[A-Za-z]:[\\/]') -or ($Value -match '^\\\\')) { return $null }
  if ($Value -match '^/') { return "'$Value' looks like a Linux absolute path. Use a Windows path (e.g. D:\tools\...) or a path relative to your home folder." }
  if ($Value -match '^\\') { return "'$Value' is rooted but has no drive letter. Use X:\... , \\server\share or a path relative to your home folder." }
  if ($Value -match '^[A-Za-z]:') { return "'$Value' is a drive-relative path. Use X:\... or a path relative to your home folder." }
  return $null
}

function Resolve-ConfiguredPathWindows {
  param([string]$Value, [string]$HomeDir, [string]$KeyName)
  $shapeError = Get-WindowsPathShapeError -Value $Value
  if ($shapeError) { throw "$KeyName is invalid: $shapeError" }
  if (($Value -match '^[A-Za-z]:[\\/]') -or ($Value -match '^\\\\')) { return $Value }
  return Join-Path $HomeDir $Value
}

# Creates $Dir (no admin) and proves it is writable. Returns $null on
# success, else the error message.
function Test-DirectoryWritable {
  param([string]$Dir)
  try {
    New-Item -ItemType Directory -Force -Path $Dir -ErrorAction Stop | Out-Null
    $probe = Join-Path $Dir (".devenv-write-test-" + [guid]::NewGuid().ToString("N"))
    [System.IO.File]::WriteAllText($probe, "x")
    Remove-Item -LiteralPath $probe -Force -ErrorAction Stop
    return $null
  } catch {
    return $_.Exception.Message
  }
}

function Read-Answer {
  param([string]$Prompt, [string]$Default)
  # Plain Write-Host on purpose: this is a question, not a log line.
  if ($Default) { Write-Host "$Prompt [$Default]: " -NoNewline } else { Write-Host "${Prompt}: " -NoNewline }
  $line = [Console]::In.ReadLine()
  if ($null -eq $line) { throw "Input closed before the configuration questions were answered" }
  $line = $line.Trim()
  if ($line -eq "") { return $Default }
  return $line
}

function Read-PathSetting {
  param([string]$Key, [string]$Default)
  while ($true) {
    $answer = Read-Answer -Prompt $Key -Default $Default
    if ([string]::IsNullOrWhiteSpace($answer)) { Write-Log -Level WARN "$Key is required and cannot be empty."; continue }
    $shapeError = Get-WindowsPathShapeError -Value $answer
    if ($shapeError) { Write-Log -Level WARN "${Key}: $shapeError"; continue }
    $resolved = Resolve-ConfiguredPathWindows -Value $answer -HomeDir $env:USERPROFILE -KeyName $Key
    $dirError = Test-DirectoryWritable -Dir $resolved
    if ($dirError) { Write-Log -Level WARN "${Key}: cannot create/write '$resolved': $dirError"; continue }
    Write-Log "$Key -> $resolved"
    return $answer
  }
}

# Asks only for $Keys (in order); every answer must be non-empty and valid.
function Read-ConfigSettings {
  param([string[]]$Keys, [hashtable]$Defaults)
  $result = [ordered]@{}
  foreach ($key in $Keys) {
    if ($key -eq "FOLDER__SHORTCUTS") {
      # Optional: Enter = the shown default (empty when there is none), "-" clears it.
      while ($true) {
        $v = Read-Answer -Prompt "FOLDER__SHORTCUTS (optional: up to 9 folders for yazi's g 1..g 9 and nav's t, separated by semicolons; absolute or ~; Enter = none/keep, - clears)" -Default $Defaults[$key]
        if ($v -eq "-") { $v = "" }
        $err = Get-ShortcutListError -Value $v
        if ($err) { Write-Log -Level WARN "${key}: $err"; continue }
        $result[$key] = $v
        break
      }
    } elseif ($ToolPinKeys -contains $key) {
      # Optional: Enter = the shown default (empty when there is none), "-" clears it.
      $what = switch ($key) {
        "RUST__VERSION" { "exact Rust version to pin, e.g. 1.101.0; empty = latest" }
        "RUST__TARGETS" { "extra rustup targets, comma-separated, e.g. aarch64-linux-android,x86_64-linux-android; empty = none" }
        { Test-VersionPinKey -Key $_ } { "exact version to pin, e.g. 1.2.3; empty = latest" }
        { Test-InstallKey -Key $_ } { "true or false: install this tool with -All / the dashboard's I" }
        "RUST__BUILD_TOOLS" { "auto, msvc or gnu: MSVC when installed or when you are an administrator (auto), else GNU + WinLibs GCC; empty = auto" }
        default { "exact Node.js version to pin, e.g. 26.15.1; empty = newest LTS" }
      }
      while ($true) {
        $v = ([string](Read-Answer -Prompt "$key (optional: $what; Enter = keep, - clears)" -Default $Defaults[$key])).Trim()
        if ($v -eq "-") { $v = "" }
        $err = Get-ToolVersionError -Key $key -Value $v
        if ($err) { Write-Log -Level WARN "${key}: $err"; continue }
        $result[$key] = $v
        break
      }
    } elseif ($OptionalKeys -contains $key) {
      # Optional: Enter = the shown default (empty when there is none), "-" clears it.
      $isJava = $key -eq "JAVA__LOCAL_PATHS"
      $exe = if ($isJava) { "java.exe" } else { "mvn.cmd" }
      $what = if ($isJava) { "existing JDK homes, separated by semicolons" } else { "an existing Maven home" }
      while ($true) {
        $v = Read-Answer -Prompt "$key (optional: $what; Enter = none/keep, - clears)" -Default $Defaults[$key]
        if ($v -eq "-") { $v = "" }
        $err = Get-LocalPathListError -Value $v -Exe $exe
        if ($err) { Write-Log -Level WARN "${key}: $err"; continue }
        $result[$key] = $v
        break
      }
    } elseif ($PathKeys -contains $key) {
      $result[$key] = Read-PathSetting -Key $key -Default $Defaults[$key]
    } elseif ($key -eq "JAVA__VERSIONS") {
      while ($true) {
        $v = Read-Answer -Prompt "JAVA__VERSIONS (comma-separated Temurin majors)" -Default $Defaults[$key]
        $list = Get-JavaVersionList -Value $v
        if (-not $list) { Write-Log -Level WARN "JAVA__VERSIONS '$v' must be a comma-separated list of positive integers (e.g. 8,11,17,21,25)."; continue }
        $result[$key] = ($list -join ",")
        break
      }
    } elseif ($key -eq "JAVA__DEFAULT") {
      # The list it must belong to: the answer just given, else the file's.
      $versionsRaw = $Defaults["JAVA__VERSIONS"]
      if ($result.Contains("JAVA__VERSIONS")) { $versionsRaw = $result["JAVA__VERSIONS"] }
      $list = Get-JavaVersionList -Value $versionsRaw
      $def = $Defaults[$key]
      if ($list -and ($def -notmatch '^[0-9]+$' -or $list -notcontains [int]$def)) {
        $def = [string]($list | Select-Object -Last 1)
        $sampleDef = $Defaults["__SAMPLE_JAVA__DEFAULT"]
        if ($sampleDef -match '^[0-9]+$' -and $list -contains [int]$sampleDef) { $def = $sampleDef }
      }
      while ($true) {
        $v = Read-Answer -Prompt "JAVA__DEFAULT (system default, one of the versions)" -Default $def
        if ($v -notmatch '^[1-9][0-9]{0,3}$') { Write-Log -Level WARN "JAVA__DEFAULT '$v' must be a positive integer."; continue }
        if ($list -and ($list -notcontains [int]$v)) { Write-Log -Level WARN "JAVA__DEFAULT $v is not in JAVA__VERSIONS ($($list -join ','))."; continue }
        $result[$key] = $v
        break
      }
    } elseif ($key -eq "GIT__NAME") {
      while ($true) {
        $v = Read-Answer -Prompt "GIT__NAME (your git user.name)" -Default $Defaults[$key]
        if ([string]::IsNullOrWhiteSpace($v)) { Write-Log -Level WARN "GIT__NAME is required and cannot be empty."; continue }
        $result[$key] = $v
        break
      }
    } elseif ($key -eq "GIT__SSL_VERIFY") {
      $def = if ($Defaults[$key] -match '^(?i:true|false)$') { $Defaults[$key].ToLowerInvariant() } else { "true" }
      while ($true) {
        $v = (Read-Answer -Prompt "GIT__SSL_VERIFY (verify git HTTPS certificates: true or false)" -Default $def).ToLowerInvariant()
        if ($v -notin @("true", "false")) { Write-Log -Level WARN "GIT__SSL_VERIFY '$v' must be true or false."; continue }
        if ($v -eq "false") { Write-Log -Level WARN "GIT__SSL_VERIFY=false turns OFF certificate verification for EVERY git HTTPS remote: credentials and code become exposed to man-in-the-middle attacks. Prefer the Windows certificate store, http.sslCAInfo or a per-host override (see git/README.md)." }
        $result[$key] = $v
        break
      }
    } else {
      while ($true) {
        $v = Read-Answer -Prompt "GIT__EMAIL (your git user.email)" -Default $Defaults[$key]
        if ([string]::IsNullOrWhiteSpace($v)) { Write-Log -Level WARN "GIT__EMAIL is required and cannot be empty."; continue }
        if ($v -notmatch '@') { Write-Log -Level WARN "GIT__EMAIL '$v' must contain '@'."; continue }
        $result[$key] = $v
        break
      }
    }
  }
  return $result
}

# Builds application.properties: a short header, then ONLY the git identity
# (always local, defaults.properties leaves it empty) and the keys whose value
# differs from defaults.properties, in $KnownKeys order, a blank line between
# sections. Everything else follows defaults.properties, so a machine picks up
# later changes made there. Never edited in place: other-OS/unknown keys and
# old comments are dropped.
function New-ConfigText {
  param($Values, [hashtable]$Defaults)
  $lines = @(
    "# Per-machine overrides, generated by prereq.ps1 (Windows). Gitignored.",
    "# Only your git identity and the values that differ from defaults.properties",
    "# (tracked: every key, its default and its documentation) are listed here;",
    "# any other key follows defaults.properties. Add a key to override it on this",
    "# machine (an empty value is an override too), delete it to follow the",
    "# default again, or re-run prereq.ps1 to be asked."
  )
  $section = $null
  foreach ($key in $KnownKeys) {
    $value = [string]$Values[$key]
    if ($key -eq "GIT__SSL_VERIFY") { $value = $value.ToLowerInvariant() }
    $isIdentity = @("GIT__NAME", "GIT__EMAIL") -contains $key
    if (-not $isIdentity -and $Defaults.ContainsKey($key) -and ($value -ceq [string]$Defaults[$key])) { continue }
    $prefix = ($key -split '__', 2)[0]
    if ($prefix -ne $section) { $lines += ""; $section = $prefix }
    $lines += "$key=$value"
  }
  $lines += ""
  return ($lines -join "`n")
}

# UTF-8 WITHOUT BOM (Set-Content -Encoding UTF8 on 5.1 would add one).
function Write-ConfigFile {
  param([string]$Path, [string]$Text)
  [System.IO.File]::WriteAllText($Path, $Text, (New-Object System.Text.UTF8Encoding($false)))
}

# Effective values: defaults.properties, with every key PRESENT in the local
# file on top (an empty local value is an override too).
function Get-EffectiveConfig {
  param([hashtable]$Local)
  $effective = @{}
  foreach ($key in $DefaultConfig.Keys) { $effective[$key] = $DefaultConfig[$key] }
  foreach ($key in $Local.Keys) { $effective[$key] = $Local[$key] }
  return $effective
}

# Saves $Answers over the current effective values, writing only overrides.
function Save-ConfigValues {
  param([string]$Path, [hashtable]$Config, $Answers)
  $effective = Get-EffectiveConfig -Local $Config
  $values = @{}
  foreach ($key in $KnownKeys) {
    if ($Answers -and $Answers.Contains($key)) { $values[$key] = $Answers[$key] } else { $values[$key] = $effective[$key] }
  }
  Write-ConfigFile -Path $Path -Text (New-ConfigText -Values $values -Defaults $DefaultConfig)
}

# Keys in the local file that are not this OS's block or a shared block (the
# other OS's block, or anything unknown) - dropped whenever the file is saved.
function Get-ExtraConfigKeys {
  param([hashtable]$Config)
  return @($Config.Keys | Where-Object { $KnownKeys -notcontains $_ } | Sort-Object)
}

# KEY=value file -> hashtable; a missing file reads as empty.
function Read-ConfigFile {
  param([string]$Path)
  $values = @{}
  if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $values }
  foreach ($l in ([System.IO.File]::ReadAllLines($Path))) {
    if ($l -match '^\s*#' -or $l -match '^\s*$') { continue }
    if ($l -match '^\s*([A-Za-z0-9_]+)\s*=(.*)$') { $values[$matches[1]] = $matches[2].Trim() }
  }
  return $values
}

# Keys whose EFFECTIVE value is invalid: required ones absent/empty/malformed,
# optional ones malformed (empty is fine).
function Get-InvalidConfigKeys {
  param([hashtable]$Config)
  $bad = @()
  foreach ($key in $OptionalKeys) {
    if ($key -eq "FOLDER__SHORTCUTS") { if (Get-ShortcutListError -Value $Config[$key]) { $bad += $key }; continue }
    if ($ToolPinKeys -contains $key) { if (Get-ToolVersionError -Key $key -Value $Config[$key]) { $bad += $key }; continue }
    $exe = if ($key -eq "JAVA__LOCAL_PATHS") { "java.exe" } else { "mvn.cmd" }
    if (Get-LocalPathListError -Value $Config[$key] -Exe $exe) { $bad += $key }
  }
  foreach ($key in $RequiredKeys) {
    $v = $Config[$key]
    if ([string]::IsNullOrWhiteSpace($v)) { $bad += $key; continue }
    if (($PathKeys -contains $key) -and (Get-WindowsPathShapeError -Value $v)) { $bad += $key; continue }
    if (($key -eq "GIT__EMAIL") -and ($v -notmatch '@')) { $bad += $key; continue }
    if (($key -eq "GIT__SSL_VERIFY") -and ($v -notmatch '^(?i:true|false)$')) { $bad += $key; continue }
    if ($key -eq "JAVA__VERSIONS" -and -not (Get-JavaVersionList -Value $v)) { $bad += $key; continue }
    if ($key -eq "JAVA__DEFAULT") {
      if ($v -notmatch '^[1-9][0-9]{0,3}$') { $bad += $key; continue }
      $list = Get-JavaVersionList -Value $Config["JAVA__VERSIONS"]
      if ($list -and ($list -notcontains [int]$v)) { $bad += $key }
    }
  }
  return $bad
}

function Get-GitConfigValue {
  param([string]$Name)
  if (-not (Get-Command git -ErrorAction SilentlyContinue)) { return "" }
  try {
    $v = & git config --global $Name 2>$null
    if ($v) { return ([string]($v | Select-Object -First 1)).Trim() }
  } catch { }
  return ""
}

$configPath = Join-Path $RepoRoot "application.properties"
$defaultsPath = Join-Path $RepoRoot "defaults.properties"
if (-not (Test-Path -LiteralPath $defaultsPath -PathType Leaf)) { throw "Missing $defaultsPath (tracked in git): restore it with 'git checkout -- defaults.properties'." }
$DefaultConfig = Read-ConfigFile -Path $defaultsPath
$interactive = Test-InteractiveSession

# Defaults shown in brackets: the effective value, else defaults.properties'
# (paths with the wrong shape) or `git config --global` (git identity).
function Get-PromptDefaults {
  param([hashtable]$Config)
  $defaults = Get-EffectiveConfig -Local $Config
  foreach ($key in $PathKeys) {
    if ([string]::IsNullOrWhiteSpace($defaults[$key]) -or (Get-WindowsPathShapeError -Value $defaults[$key])) { $defaults[$key] = $DefaultConfig[$key] }
  }
  $defaults["__SAMPLE_JAVA__DEFAULT"] = $DefaultConfig["JAVA__DEFAULT"]
  if (-not (Get-JavaVersionList -Value $defaults["JAVA__VERSIONS"])) { $defaults["JAVA__VERSIONS"] = $DefaultConfig["JAVA__VERSIONS"] }
  if ($defaults["GIT__SSL_VERIFY"] -notmatch '^(?i:true|false)$') { $defaults["GIT__SSL_VERIFY"] = "true" }
  if ([string]::IsNullOrWhiteSpace($defaults["GIT__NAME"])) { $defaults["GIT__NAME"] = Get-GitConfigValue -Name "user.name" }
  if ([string]::IsNullOrWhiteSpace($defaults["GIT__EMAIL"])) { $defaults["GIT__EMAIL"] = Get-GitConfigValue -Name "user.email" }
  return $defaults
}

# "default" / "override" marker for the settings table.
function Get-ValueSource {
  param([hashtable]$Local, [string]$Key)
  if (-not $Local.ContainsKey($Key)) { return "default" }
  if ($DefaultConfig.ContainsKey($Key) -and ($Local[$Key] -ceq [string]$DefaultConfig[$Key])) { return "default" }
  return "override"
}

$blocksText = "WINDOWS__, GIT__, JAVA__, MAVEN__, RUST__, NODE__ and FOLDER__"
if (-not (Test-Path -LiteralPath $configPath) -and -not $interactive) {
  # Only the (empty) git identity: the check below then fails by design.
  Save-ConfigValues -Path $configPath -Config @{} -Answers $null
  Write-Log "Non-interactive session: created $configPath with an empty git identity (everything else follows defaults.properties)."
}

if ($interactive) {
  if (-not (Test-Path -LiteralPath $configPath)) {
    Write-Log "No application.properties yet - everything follows defaults.properties except what you set for this machine. Answer the questions below (Enter keeps the [default])."
  }
  while ($true) {
    $cfg = Read-ConfigFile -Path $configPath
    $eff = Get-EffectiveConfig -Local $cfg
    $missing = @(Get-InvalidConfigKeys -Config $eff)
    $extra = @(Get-ExtraConfigKeys -Config $cfg)
    if ($extra.Count -gt 0 -and -not $extraWarned) {
      Write-Log -Level WARN "$configPath has key(s) outside the $blocksText blocks (other OS or unknown): $($extra -join ', '). They will be REMOVED when the file is saved below."
      $extraWarned = $true
    }
    if ($missing.Count -gt 0) {
      Write-Log -Level WARN "Missing/empty/invalid value(s): $($missing -join ', ') - asking for them now."
      $answers = Read-ConfigSettings -Keys $missing -Defaults (Get-PromptDefaults -Config $cfg)
      Save-ConfigValues -Path $configPath -Config $cfg -Answers $answers
      Write-Log "Saved $configPath."
      continue
    }
    Write-Log "Settings (defaults.properties + overrides from $configPath):"
    foreach ($key in $KnownKeys) {
      $shown = $eff[$key]
      if ($PathKeys -contains $key) { $shown = Resolve-ConfiguredPathWindows -Value $eff[$key] -HomeDir $env:USERPROFILE -KeyName $key }
      Write-Host "  $($key.PadRight(33)) $((Get-ValueSource -Local $cfg -Key $key).PadRight(9)) $shown"
    }
    $choice = $null
    while (-not $choice) {
      $a = (Read-Answer -Prompt "Use these settings? [Y/n/e]" -Default "y").ToLowerInvariant()
      if ($a -in @("y", "yes")) { $choice = "y" } elseif ($a -in @("n", "no")) { $choice = "n" } elseif ($a -in @("e", "edit")) { $choice = "e" }
      else { Write-Log -Level WARN "Please answer Y, n or e." }
    }
    if ($choice -eq "y") {
      # Confirmed: normalize the file to overrides only (drops other-OS/unknown
      # keys and values equal to defaults.properties) when that changes it.
      $normalized = New-ConfigText -Values $eff -Defaults $DefaultConfig
      $current = ""
      if (Test-Path -LiteralPath $configPath) { $current = [System.IO.File]::ReadAllText($configPath) }
      if ($normalized -ne $current) {
        Write-ConfigFile -Path $configPath -Text $normalized
        Write-Log "Saved $configPath with only your git identity and the overrides."
      }
      break
    }
    if ($choice -eq "n") {
      Write-Log -Level WARN "Aborted by user: nothing was installed and $configPath was left untouched. Edit it and re-run prereq.ps1."
      exit 1
    }
    $answers = Read-ConfigSettings -Keys $EditKeys -Defaults (Get-PromptDefaults -Config $cfg)
    Save-ConfigValues -Path $configPath -Config $cfg -Answers $answers
    Write-Log "Saved $configPath."
  }
} else {
  $cfgNow = Read-ConfigFile -Path $configPath
  $extra = @(Get-ExtraConfigKeys -Config $cfgNow)
  if ($extra.Count -gt 0) {
    Write-Log -Level WARN "$configPath has key(s) outside the $blocksText blocks (other OS or unknown): $($extra -join ', '). Left untouched (non-interactive); an interactive prereq run removes them."
  }
  $missing = @(Get-InvalidConfigKeys -Config (Get-EffectiveConfig -Local $cfgNow))
  if ($missing.Count -gt 0) {
    throw "Non-interactive session and missing/empty/invalid value(s): $($missing -join ', '). Set them in $configPath (see defaults.properties) or run prereq.ps1 from an interactive console."
  }
  Write-Log "Non-interactive session: using defaults.properties + $configPath as is, no questions asked."
}

# Resolve AFTER the prompts, so everything below (pwsh7 download/install)
# uses the confirmed values.
$rawConfig = Get-EffectiveConfig -Local (Read-ConfigFile -Path $configPath)
$downloadsDir = Resolve-ConfiguredPathWindows -Value $rawConfig["WINDOWS__DOWNLOADS_DIR"] -HomeDir $env:USERPROFILE -KeyName "WINDOWS__DOWNLOADS_DIR"
$installDir = Resolve-ConfiguredPathWindows -Value $rawConfig["WINDOWS__INSTALL_DIR"] -HomeDir $env:USERPROFILE -KeyName "WINDOWS__INSTALL_DIR"
$backupDir = Resolve-ConfiguredPathWindows -Value $rawConfig["WINDOWS__BACKUP_DIR"] -HomeDir $env:USERPROFILE -KeyName "WINDOWS__BACKUP_DIR"
New-Item -ItemType Directory -Force -Path $downloadsDir | Out-Null
New-Item -ItemType Directory -Force -Path $installDir | Out-Null
Write-Log "DownloadsDir: $downloadsDir"
Write-Log "InstallDir:   $installDir"
Write-Log "BackupDir:    $backupDir"

# --- Step 1: is pwsh7 already available anywhere on PATH? -------------
$existing = Get-Command pwsh -ErrorAction SilentlyContinue
$destDir = Join-Path $installDir "pwsh7"
$pwshExe = Join-Path $destDir "pwsh.exe"

if ($existing) {
  Write-Log "pwsh already on PATH at $($existing.Source) - skipping download"
  $pwshExe = $existing.Source
} elseif (Test-Path $pwshExe) {
  Write-Log "pwsh7 already installed at $pwshExe - skipping download"
} else {
  Write-Log "pwsh7 not found - downloading PowerShell 7 (portable, no admin)"

  # --- Step 2: resolve the latest release asset URL -------------------
  $repo = "PowerShell/PowerShell"
  $pattern = '^PowerShell-[\d.]+-win-x64\.zip$'
  Write-Log "Querying GitHub API for latest release of $repo"
  try {
    $release = Invoke-RestMethod -UseBasicParsing -TimeoutSec 30 -Uri "https://api.github.com/repos/$repo/releases/latest" -Headers @{ "User-Agent" = "dotfiles-bootstrap" }
  } catch {
    throw "Timed out or failed reaching GitHub API for $repo after 30s (offline? behind a proxy/firewall?): $($_.Exception.Message)"
  }
  $asset = $release.assets | Where-Object { $_.name -match $pattern } | Select-Object -First 1
  if (-not $asset) {
    throw "No release asset matching '$pattern' found in latest release of $repo"
  }
  $url = $asset.browser_download_url
  Write-Log "Resolved download URL: $url"

  # --- Step 3: download the zip into DownloadsDir (guarded with a timeout,
  # kept afterwards - not deleted - so a re-run skips re-downloading it) ---
  $zipFileName = Split-Path -Leaf ([Uri]$url).AbsolutePath
  $zipPath = Join-Path $downloadsDir $zipFileName
  if (Test-Path $zipPath) {
    Write-Log "Already downloaded at $zipPath - skipping download"
  } else {
    Write-Log "Downloading to $zipPath (timeout 300s)"
    try {
      Invoke-WebRequest -UseBasicParsing -TimeoutSec 300 -Uri $url -OutFile $zipPath
    } catch {
      throw "Timed out or failed downloading $url after 300s (offline? behind a proxy/firewall?): $($_.Exception.Message)"
    }
  }
  Write-Log "$((Get-Item $zipPath).Length) bytes - extracting to $destDir"

  # --- Step 4: extract ---------------------------------------------------
  New-Item -ItemType Directory -Force -Path $destDir | Out-Null
  Expand-Archive -Path $zipPath -DestinationPath $destDir -Force

  if (-not (Test-Path $pwshExe)) {
    throw "pwsh.exe not found at $pwshExe after extracting - archive layout may have changed"
  }
  Write-Log "pwsh7 extracted successfully to $pwshExe"
}

# --- Step 5: put pwsh7 on PATH (user scope, persisted + current session) ---
Write-Log "Adding $destDir to user PATH"
$current = [Environment]::GetEnvironmentVariable("Path", "User")
$parts = @()
if ($current) { $parts = $current -split ";" }
if (-not ($parts -contains $destDir)) {
  $new = if ($current) { "$current;$destDir" } else { $destDir }
  [Environment]::SetEnvironmentVariable("Path", $new, "User")
}
if (($env:Path -split ";") -notcontains $destDir) {
  $env:Path = "$env:Path;$destDir"
}

# --- Step 6: allow local (unsigned) scripts to run for CurrentUser ---------
# No admin needed - CurrentUser scope only. RemoteSigned still blocks
# unsigned scripts *downloaded* from the internet (their Zone.Identifier
# marks them), but allows the ones in this repo to run without needing
# -ExecutionPolicy Bypass on every single `pwsh -File ...` invocation.
$currentPolicy = Get-ExecutionPolicy -Scope CurrentUser
Write-Log "Current CurrentUser execution policy: $currentPolicy"
if ($currentPolicy -ne "RemoteSigned" -and $currentPolicy -ne "Unrestricted" -and $currentPolicy -ne "Bypass") {
  Write-Log "Setting CurrentUser execution policy to RemoteSigned"
  Set-ExecutionPolicy -Scope CurrentUser -ExecutionPolicy RemoteSigned -Force
}

Write-Log "pwsh7 executable: $pwshExe"
$pwshVersion = & $pwshExe -NoProfile -Command '$PSVersionTable.PSVersion.ToString()'
Write-Log "pwsh7 version: $pwshVersion"

# --- Step 7: next step (no hand-off: PATH changes only reach NEW terminals) -
Write-Log "Done. Open a NEW terminal, cd to $RepoRoot and run:"
Write-Log "  pwsh ./main.ps1         (interactive menu: pick the tools to install)"
Write-Log "  pwsh ./main.ps1 -All    (install everything, non-interactive)"
Write-Log "  pwsh ./main.ps1 -List   (list the available tools)"
