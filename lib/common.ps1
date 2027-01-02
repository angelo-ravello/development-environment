# Shared helpers for main.ps1 and every tool's install.ps1 in this
# repo. This file targets pwsh7 (PowerShell Core) and runs unmodified on
# both Windows and Linux - it uses the $IsWindows/$IsLinux automatic
# variables, which only exist under pwsh7 (NOT Windows PowerShell 5.1).
# That's why prereq.ps1 and prereq.sh, which install
# pwsh7 itself, deliberately do NOT dot-source this file.
#
# Everything here installs into the current user's profile only - no
# admin/sudo required. There is no external orchestration tool (rotz or
# otherwise) anywhere in this repo - main.ps1 calls every tool's
# install.ps1 directly, in an explicit, hardcoded order.

# Standard log line format used by every script in this repo:
#   [yyyy-MM-dd HH:mm:ss.fff] [LEVEL] [tag] message
# The millisecond timestamp is the point - it's what lets you look at two
# consecutive lines and see exactly how long the gap between them was,
# which is the main tool for figuring out where a hang or a slow step is
# when something goes wrong. Level is one of INFO/WARN/ERROR, padded to a
# fixed width so lines stay aligned in the terminal, and color-coded
# (Yellow/Red) so a WARN/ERROR jumps out when scanning a long scrollback -
# `-ForegroundColor` renders correctly in both Windows Terminal and Linux
# terminals under pwsh7.
function Write-Log {
  param(
    [Parameter(Mandatory)][AllowEmptyString()][string]$Message,
    [ValidateSet("INFO", "WARN", "ERROR")][string]$Level = "INFO",
    [string]$Tag = "common"
  )
  $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss.fff"
  $line = "[$timestamp] [$($Level.PadRight(5))] [$Tag] $Message"
  switch ($Level) {
    "WARN"  { Write-Host $line -ForegroundColor Yellow }
    "ERROR" { Write-Host $line -ForegroundColor Red }
    default { Write-Host $line }
  }
}

# Resolves the current user's home directory the same way everywhere in
# this repo that needs one (Get-BootstrapPaths, Sync-DotLink, and several
# install.ps1 scripts all used to repeat this same "$IsWindows ? USERPROFILE
# : HOME" pair inline) - one place to get it right instead of five.
function Get-HomeDir {
  if ($IsWindows) { return $env:USERPROFILE }
  if ($IsLinux) { return $HOME }
}

# Runs $Action as a named, timed stage: logs when it starts, how long it
# took, and whether it succeeded or failed - the single mechanism behind
# every "step" main.ps1 runs, so every stage is logged exactly the
# same way with no copy-pasted try/catch boilerplate per call site.
#
# -ContinueOnError: log the failure (as ERROR) and return $false instead
# of throwing. Used for every stage except the ones later stages can't
# possibly succeed without (mise, git) - those are left to throw and abort
# the whole bootstrap, since continuing past them would just produce a
# longer, more confusing cascade of unrelated failures.
function Invoke-Stage {
  param(
    [Parameter(Mandatory)][string]$Name,
    [Parameter(Mandatory)][scriptblock]$Action,
    # Passed to $Action. Use this instead of .GetNewClosure(): a closure gets
    # its own copy of $LASTEXITCODE, which native commands never update, so
    # every exit-code check run inside it would read a stale value.
    [object[]]$ArgumentList = @(),
    [switch]$ContinueOnError
  )
  Write-Log -Tag "bootstrap" -Message "Starting stage: $Name"
  $sw = [System.Diagnostics.Stopwatch]::StartNew()
  try {
    & $Action @ArgumentList
    $sw.Stop()
    Write-Log -Tag "bootstrap" -Message "Finished stage: $Name (elapsed $([math]::Round($sw.Elapsed.TotalSeconds, 3))s)"
    return $true
  } catch {
    $sw.Stop()
    Write-Log -Tag "bootstrap" -Level "ERROR" -Message "Stage FAILED: $Name (elapsed $([math]::Round($sw.Elapsed.TotalSeconds, 3))s) - $($_.Exception.Message)"
    if (-not $ContinueOnError) { throw }
    return $false
  }
}

# Resolves one raw directory value from application.properties into a final
# absolute path:
#   - Already absolute FOR THE CURRENT OS (Windows: "D:\..."/"D:/..." or a
#     "\\server\share" UNC path; Linux: starts with "/") -> used exactly as
#     given, never joined with home.
#   - Absolute but shaped for the OTHER OS (a leading "/" path under a
#     WINDOWS__ key, a drive-letter path under a LINUX__ key) -> throws a
#     clear error naming the key. Windows and Linux paths are never
#     interchangeable - backslashes and drive letters mean nothing on Linux,
#     and a leading "/" is just another path segment on Windows, not root.
#   - Otherwise (e.g. ".local/downloads") -> relative, joined with $HomeDir.
function Resolve-ConfiguredPath {
  param(
    [Parameter(Mandatory)][string]$Value,
    [Parameter(Mandatory)][string]$HomeDir,
    [Parameter(Mandatory)][string]$KeyName   # full key (e.g. WINDOWS__INSTALL_DIR), only used to make error messages point at the right key
  )
  $looksWindowsAbsolute = ($Value -match '^[A-Za-z]:[\\/]') -or ($Value -match '^\\\\')
  $looksLinuxAbsolute = $Value -match '^/'

  if ($IsWindows) {
    if ($looksWindowsAbsolute) { return $Value }
    if ($looksLinuxAbsolute) {
      throw "$KeyName is set to '$Value', which looks like a Linux absolute path, but $KeyName is read on Windows. Use a Windows path (e.g. D:\tools\...) or a path relative to your home folder."
    }
  }
  if ($IsLinux) {
    if ($looksLinuxAbsolute) { return $Value }
    if ($looksWindowsAbsolute) {
      throw "$KeyName is set to '$Value', which looks like a Windows absolute path, but $KeyName is read on Linux. Use a Linux path (e.g. /opt/tools/...) or a path relative to your home folder."
    }
  }

  # $Value comes straight from application.properties and may use either
  # slash style (e.g. ".local/downloads") - normalize it to this OS's
  # separator before joining, so the result is never a Windows base path
  # with a stray "/" spliced in (or vice versa on Linux).
  $normalized = $Value -replace '[\\/]', [System.IO.Path]::DirectorySeparatorChar
  return Join-Path $HomeDir $normalized
}

# Reads one KEY=value file into a hashtable (empty hashtable when the file
# does not exist). Plain text on purpose: prereq.ps1 (Windows PowerShell 5.1)
# and prereq.sh (bash) parse the same files by hand, before pwsh7 exists.
# Blank lines and lines starting with "#" are ignored; values are trimmed
# and need no quoting. Empty values are kept (as empty strings).
function Read-PropertiesFile {
  param([Parameter(Mandatory)][string]$Path)
  $values = @{}
  if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $values }
  foreach ($line in (Get-Content -LiteralPath $Path)) {
    if ($line -match '^\s*#' -or $line -match '^\s*$') { continue }
    if ($line -match '^\s*([A-Za-z0-9_]+)\s*=(.*)$') { $values[$matches[1]] = $matches[2].Trim() }
  }
  return $values
}

# The two configuration layers (see defaults.properties' header):
#   Defaults  - <repo root>/defaults.properties, tracked, the same everywhere;
#   Local     - <repo root>/application.properties, per machine, gitignored;
#   Effective - Defaults with every key PRESENT in Local on top (an empty
#               local value is an override too, e.g. "no pin" for RUST__VERSION);
#   Source    - per effective key: "default", "local" (same value as the
#               default) or "override" (differs from the default / local only).
function Get-AppConfigLayers {
  $repoRoot = Split-Path -Parent $PSScriptRoot
  $defaultsPath = Join-Path $repoRoot "defaults.properties"
  if (-not (Test-Path -LiteralPath $defaultsPath -PathType Leaf)) { throw "Missing $defaultsPath (tracked in git): restore it with 'git checkout -- defaults.properties'." }
  $defaults = Read-PropertiesFile -Path $defaultsPath
  $local = Read-PropertiesFile -Path (Join-Path $repoRoot "application.properties")
  $effective = @{}
  $source = @{}
  foreach ($key in $defaults.Keys) { $effective[$key] = $defaults[$key]; $source[$key] = "default" }
  foreach ($key in $local.Keys) {
    $effective[$key] = $local[$key]
    $source[$key] = if ($defaults.ContainsKey($key) -and $defaults[$key] -ceq $local[$key]) { "local" } else { "override" }
  }
  return [pscustomobject]@{ Defaults = $defaults; Local = $local; Effective = $effective; Source = $source }
}

# The effective configuration (defaults.properties + application.properties
# overrides) as one hashtable of KEY=value pairs (WINDOWS__INSTALL_DIR,
# GIT__NAME, JAVA__VERSIONS, ...).
function Get-AppConfig {
  return (Get-AppConfigLayers).Effective
}

# Returns one value from application.properties (see Get-AppConfig). A
# missing key throws; an empty value is returned as "" unless -Required is
# given, which also throws on empty - with an error naming the key.
function Get-AppConfigValue {
  param(
    [Parameter(Mandatory)][string]$Key,
    [switch]$Required
  )
  $config = Get-AppConfig
  if (-not $config.ContainsKey($Key)) {
    throw "No value for $Key in application.properties or defaults.properties"
  }
  if ($Required -and [string]::IsNullOrWhiteSpace($config[$Key])) {
    throw "$Key is empty (application.properties / defaults.properties)"
  }
  return $config[$Key]
}

# Parses the raw JAVA__VERSIONS ("8, 11,17") and JAVA__DEFAULT ("25") strings
# into [pscustomobject]@{ Versions = [int[]] sorted ascending, no duplicates;
# Default = [int] }. Throws a clear error when a version is not a positive
# integer, the list is empty, or the default is not in the list.
function ConvertTo-JavaConfig {
  param([string]$Versions, [string]$Default, [string]$LocalPaths = "")
  if ([string]::IsNullOrWhiteSpace($Versions)) { throw "JAVA__VERSIONS is empty (expected e.g. 8,11,17,21,25)" }
  if ([string]::IsNullOrWhiteSpace($Default)) { throw "JAVA__DEFAULT is empty (expected one of JAVA__VERSIONS)" }
  $list = @()
  foreach ($part in ($Versions -split ',')) {
    $p = $part.Trim()
    if ($p -notmatch '^[1-9][0-9]{0,3}$') { throw "JAVA__VERSIONS entry '$p' is not a positive integer (in '$Versions')" }
    $list += [int]$p
  }
  $list = @($list | Sort-Object -Unique)
  $d = $Default.Trim()
  if ($d -notmatch '^[1-9][0-9]{0,3}$') { throw "JAVA__DEFAULT '$d' is not a positive integer" }
  if ($list -notcontains [int]$d) { throw "JAVA__DEFAULT $d is not in JAVA__VERSIONS ($($list -join ','))" }
  return [pscustomobject]@{ Versions = [int[]]$list; Default = [int]$d; LocalPaths = [string[]]@(ConvertTo-LocalPathList -Value $LocalPaths) }
}

# Splits a JAVA__LOCAL_PATHS value ("C:\jdk8; C:\jdk21") on ";" (both OSes),
# trims spaces and surrounding double quotes, and drops empty items. Returns
# an array (possibly empty - wrap the call in @() to be safe).
function ConvertTo-LocalPathList {
  param([AllowEmptyString()][string]$Value)
  $list = @()
  foreach ($part in ($Value -split ';')) {
    $p = $part.Trim().Trim('"').Trim()
    if ($p) { $list += $p }
  }
  return $list
}

# Error message when $Path is not a valid FOLDER__SHORTCUTS entry shape for the
# current OS ("~", "~/...", "~\...", or an absolute path: X:\... / X:/... /
# \\server\share on Windows, /... on Linux), else $null. Existence is NOT
# checked here (yazi/install.ps1 warns and skips a missing folder).
function Get-ShortcutPathShapeError {
  param([Parameter(Mandatory)][string]$Path)
  if ($Path -match '^~([\\/]|$)') { return $null }
  if ($IsWindows) {
    if (($Path -match '^[A-Za-z]:[\\/]') -or ($Path -match '^\\\\')) { return $null }
    return "'$Path' must be an absolute Windows path (X:\... or \\server\share) or start with ~."
  }
  if ($Path.StartsWith('/')) { return $null }
  return "'$Path' must be an absolute Linux path (starting with /) or start with ~."
}

# Turns a FOLDER__SHORTCUTS value ("<path>[;<path>...]") into yazi keymap
# blocks: the i-th USABLE folder (1-based, contiguous) becomes
# `g <i>` -> `cd "<path>"`, described as "Go to <leaf folder name>". "~"
# resolves to $HomeDir; paths are written with forward slashes inside a
# double-quoted yazi argument (yazi splits `run` with shell-words rules, where
# a backslash is an escape and double quotes keep spaces together), then the
# whole `run` is a TOML basic string. An entry with the wrong shape for this
# OS, one containing a double quote (or a backslash on Linux), or one that is
# not an existing folder is skipped with a WARN and does NOT consume a number.
# At most 9 are used (keys 1-9); the rest are ignored with a WARN.
function Get-YaziShortcutBlocks {
  param([AllowEmptyString()][string]$Value, [string]$HomeDir = (Get-HomeDir))
  $max = 9
  $blocks = @()
  $items = @(ConvertTo-LocalPathList -Value $Value)
  for ($i = 0; $i -lt $items.Count; $i++) {
    $raw = $items[$i]
    if ($blocks.Count -ge $max) {
      Write-Log -Tag "yazi" -Level "WARN" -Message "FOLDER__SHORTCUTS: only $max shortcuts (g 1 - g 9) are supported - ignoring the remaining $($items.Count - $i) entr$(if ($items.Count - $i -eq 1) { 'y' } else { 'ies' }) starting at '$raw'"
      break
    }
    $shapeError = Get-ShortcutPathShapeError -Path $raw
    if ($shapeError) { Write-Log -Tag "yazi" -Level "WARN" -Message "FOLDER__SHORTCUTS: skipping $shapeError"; continue }
    $full = if ($raw.StartsWith('~')) { $HomeDir + $raw.Substring(1) } else { $raw }
    if ($IsWindows) { $full = $full.Replace('\', '/') }
    # Drop trailing slashes, but keep a root ("D:/" - "D:" alone is
    # drive-relative - or "/") intact.
    if ($full -match '^[A-Za-z]:/*$') { $full = $full.Substring(0, 2) + '/' }
    elseif ($full -match '^/+$') { $full = '/' }
    else { $full = $full.TrimEnd('/') }
    if ($full -match '["\\]') { Write-Log -Tag "yazi" -Level "WARN" -Message "FOLDER__SHORTCUTS: skipping '$raw' (a double quote or backslash in the path cannot be passed to yazi's cd)"; continue }
    if (-not (Test-Path -LiteralPath $full -PathType Container)) { Write-Log -Tag "yazi" -Level "WARN" -Message "FOLDER__SHORTCUTS: skipping '$raw' ('$full' does not exist or is not a folder)"; continue }
    $leaf = ($full -split '/') | Where-Object { $_ } | Select-Object -Last 1
    if (-not $leaf -or $leaf -match '^[A-Za-z]:$') { $leaf = $full }
    $n = $blocks.Count + 1
    Write-Log -Tag "yazi" -Message "Shortcut: g $n -> $full"
    $blocks += ('[[mgr.prepend_keymap]]' + "`n" + 'on = [ "g", "' + $n + '" ]' + "`n" + 'run = "cd \"' + $full + '\""' + "`n" + 'desc = "Go to ' + $leaf + '"')
  }
  return $blocks
}

# Makes Windows' own curl.exe (Schannel) tolerate an unreachable revocation
# server, the curl twin of git's http.schannelCheckRevoke=best-effort: behind
# SSL inspection / a proxy the CRL/OCSP servers often cannot be reached, and
# every download then fails with CRYPT_E_NO_REVOCATION_CHECK - e.g.
# nvim-treesitter's parser downloads ("Error during download"). Revocation is
# still checked when the servers answer; a revoked or untrusted certificate is
# still rejected. The option is Schannel-only (curl docs,
# cmdline-opts/ssl-revoke-best-effort.md), so this runs on Windows only.
# $Path is the curl config file; on Windows curl reads %USERPROFILE%\.curlrc
# (curl docs, cmdline-opts/config.md: after $CURL_HOME/.curlrc,
# $XDG_CONFIG_HOME/curlrc and $HOME/.curlrc, first file found wins).
# Idempotent and non-destructive: only appends the one line when it is
# missing, every other line of an existing file is kept.
function Set-CurlRevokeBestEffort {
  param([Parameter(Mandatory)][string]$Path)
  $option = "ssl-revoke-best-effort"
  $lines = @(if (Test-Path -LiteralPath $Path) { Get-Content -LiteralPath $Path })
  if ($lines | Where-Object { $_.Trim() -match "^-{0,2}$option(\s*$|\s*=)" }) {
    Write-Log -Tag "bootstrap" -Message "OK  curl $option already in $Path"
    return
  }
  $block = @(
    "# Added by development-environment (main.ps1): ignore an unreachable"
    "# revocation server (proxy / SSL inspection), still reject revoked certs."
    $option
  )
  if ($lines.Count -gt 0 -and $lines[-1].Trim() -ne "") { $block = @("") + $block }
  Add-Content -LiteralPath $Path -Value $block -Encoding utf8NoBOM
  Write-Log -Tag "bootstrap" -Message "SET curl $option in $Path"
}

# Reads the "g <key>" jumps out of a yazi keymap.toml text (the generated
# one yazi/install.ps1 deploys), so the `y` shell wrapper can offer the same
# jumps from the command line (`y gz`, `y g1`, ...) and can never drift from
# what `g <key>` does inside yazi. Only two-key sequences "g" + one letter or
# digit are taken, and only two kinds of `run`: "plugin zoxide" (Kind
# zoxide) and "cd <path>" / "cd \"<path>\"" (Kind cd, "~" expanded to
# $HomeDir). Anything else is ignored. Returns objects with Keys ("gz"),
# Kind and Path, in file order; a later duplicate of the same Keys is
# dropped (prepend_keymap: the first entry wins inside yazi too).
function Get-YaziJumpTable {
  param([AllowEmptyString()][string]$KeymapText, [string]$HomeDir = (Get-HomeDir))
  $jumps = [System.Collections.Generic.List[object]]::new()
  $seen = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
  foreach ($section in ($KeymapText -split '\[\[mgr\.prepend_keymap\]\]' | Select-Object -Skip 1)) {
    $on = [regex]::Match($section, '(?m)^\s*on\s*=\s*\[\s*"g"\s*,\s*"([A-Za-z0-9])"\s*\]')
    $run = [regex]::Match($section, '(?m)^\s*run\s*=\s*"((?:[^"\\]|\\.)*)"')
    if (-not $on.Success -or -not $run.Success) { continue }
    $keys = "g" + $on.Groups[1].Value
    if (-not $seen.Add($keys)) { continue }
    # TOML basic-string escapes used in these files: \\ and \"
    $cmd = [regex]::Replace($run.Groups[1].Value, '\\(["\\])', '$1').Trim()
    if ($cmd -eq "plugin zoxide") {
      $jumps.Add([pscustomobject]@{ Keys = $keys; Kind = "zoxide"; Path = $null })
      continue
    }
    $cd = [regex]::Match($cmd, '^cd\s+(.+)$')
    if (-not $cd.Success) { continue }
    $path = $cd.Groups[1].Value.Trim()
    if ($path.Length -ge 2 -and $path.StartsWith('"') -and $path.EndsWith('"')) { $path = $path.Substring(1, $path.Length - 2) }
    if ($path -match '^~([\\/]|$)') { $path = $HomeDir + $path.Substring(1) }
    $jumps.Add([pscustomobject]@{ Keys = $keys; Kind = "cd"; Path = $path })
  }
  return $jumps.ToArray()
}

# Idempotently writes $Content between two marker comment lines in
# $ProfilePath (a shell profile: $PROFILE.CurrentUserAllHosts, ~/.bashrc):
# if the markers are already there (from a previous run), everything between
# them is replaced in place - so re-running a stage after its block changes
# updates it instead of piling up duplicate definitions. If the markers
# aren't there yet, the whole block is appended. Everything outside the
# markers is left alone. Used by yazi (the `y` wrapper) and nav (t, zoxide,
# recent folders).
# An existing profile is copied to <BackupDir>/<timestamp>/ before it is
# changed; nothing is written (and nothing backed up) when the block is
# already identical.
function Set-ManagedBlock {
  param(
    [Parameter(Mandatory)][string]$ProfilePath,
    [Parameter(Mandatory)][string]$BeginMarker,
    [Parameter(Mandatory)][string]$EndMarker,
    [Parameter(Mandatory)][string[]]$Content,
    [Parameter(Mandatory)][string]$BackupDir,
    [string]$Tag = "common"
  )

  $parent = Split-Path -Parent $ProfilePath
  if ($parent -and -not (Test-Path $parent)) { New-Item -ItemType Directory -Force -Path $parent | Out-Null }
  if (-not (Test-Path $ProfilePath)) { New-Item -ItemType File -Path $ProfilePath -Force | Out-Null }

  # @() is load-bearing: Get-Content of an empty file (a brand new profile,
  # created just above) returns $null, and [array]::IndexOf($null, ...)
  # throws - which failed the whole yazi stage on fresh machines, so `y`
  # was never installed there.
  $existing = @(Get-Content -Path $ProfilePath)
  $beginIdx = [array]::IndexOf($existing, $BeginMarker)
  $endIdx = [array]::IndexOf($existing, $EndMarker)
  $block = @($BeginMarker) + $Content + @($EndMarker)

  if ($beginIdx -ge 0 -and $endIdx -gt $beginIdx) {
    $current = @($existing[$beginIdx..$endIdx])
    if (($current -join "`n") -ceq ($block -join "`n")) {
      Write-Log -Tag $Tag -Message "OK: managed block in $ProfilePath is up to date"
      return
    }
  }

  if ($existing.Count -gt 0) {
    $timestamp = Get-Date -Format "yyyyMMdd-HHmmss"
    $backupPath = Join-Path $BackupDir $timestamp (Split-Path -Leaf $ProfilePath)
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $backupPath) | Out-Null
    Copy-Item -LiteralPath $ProfilePath -Destination $backupPath -Force
    Write-Log -Tag $Tag -Message "Backed up $ProfilePath -> $backupPath"
  }

  if ($beginIdx -ge 0 -and $endIdx -gt $beginIdx) {
    Write-Log -Tag $Tag -Message "Updating existing managed block in $ProfilePath"
    $before = $beginIdx -gt 0 ? $existing[0..($beginIdx - 1)] : @()
    $after = $endIdx -lt $existing.Count - 1 ? $existing[($endIdx + 1)..($existing.Count - 1)] : @()
    @($before + $block + $after) | Set-Content -Path $ProfilePath
  } else {
    Write-Log -Tag $Tag -Message "Appending managed block to $ProfilePath"
    Add-Content -Path $ProfilePath -Value ""
    Add-Content -Path $ProfilePath -Value $block
  }
}

# Body lines of the `y` shell wrapper (yazi's official cwd-file wrapper)
# for "pwsh" or "bash", extended with the jumps from Get-YaziJumpTable:
# `y gz` picks a recent directory with zoxide + fzf and opens yazi there
# (Esc = nothing opens), `y g1` / `y ge` / ... opens yazi in that jump's
# folder. Only a single argument that is not an existing path is treated as
# a jump (an existing folder named "gz" wins), and matching is
# case-sensitive (`g C` is a drive, `g c` yazi's ~/.config). Any other
# arguments are passed to yazi unchanged.
function New-YaziWrapperLines {
  param(
    [Parameter(Mandatory)][ValidateSet("pwsh", "bash")][string]$Shell,
    [object[]]$Jumps = @()
  )
  if ($Shell -eq "pwsh") {
    $lines = @(
      'function y {',
      '  $yaziArgs = @($args)',
      '  if ($args.Count -eq 1 -and -not (Test-Path -LiteralPath ([string]$args[0]))) {',
      '    $jump = switch -CaseSensitive -Exact ([string]$args[0]) {'
    )
    foreach ($j in $Jumps) {
      $value = if ($j.Kind -eq "zoxide") { ':zoxide' } else { $j.Path }
      $lines += "      '$($j.Keys)' { '$($value.Replace("'", "''"))' }"
    }
    $lines += @(
      '    }',
      "    if (`$jump -eq ':zoxide') {",
      '      $jump = zoxide query -i',
      '      if ([string]::IsNullOrEmpty($jump)) { return }',
      '    }',
      '    if ($jump) { $yaziArgs = @($jump) }',
      '  }',
      '  $tmp = [System.IO.Path]::GetTempFileName()',
      '  yazi @yaziArgs --cwd-file="$tmp"',
      '  $cwd = Get-Content -Path $tmp -Encoding UTF8',
      '  if (-not [String]::IsNullOrEmpty($cwd) -and $cwd -ne $PWD.Path) {',
      '    Set-Location -LiteralPath $cwd',
      '  }',
      '  Remove-Item -Path $tmp -Force',
      '}'
    )
    return $lines
  }
  $lines = @(
    'function y() {',
    '  if [ "$#" -eq 1 ] && [ ! -e "$1" ]; then',
    '    local jump=""',
    '    case "$1" in'
  )
  foreach ($j in $Jumps) {
    if ($j.Kind -eq "zoxide") {
      $lines += "      $($j.Keys)) jump=`"`$(zoxide query -i)`" || return ;;"
    } else {
      $lines += "      $($j.Keys)) jump='$($j.Path.Replace("'", "'\''"))' ;;"
    }
  }
  $lines += @(
    '    esac',
    '    [ -n "$jump" ] && set -- "$jump"',
    '  fi',
    '  local tmp="$(mktemp -t "yazi-cwd.XXXXXX")"',
    '  yazi "$@" --cwd-file="$tmp"',
    '  if cwd="$(cat -- "$tmp")" && [ -n "$cwd" ] && [ "$cwd" != "$PWD" ]; then',
    '    cd -- "$cwd" || exit',
    '  fi',
    '  rm -f -- "$tmp"',
    '}'
  )
  return $lines
}

# Reads and validates JAVA__VERSIONS / JAVA__DEFAULT (required) and
# JAVA__LOCAL_PATHS (optional, may be absent or empty) from the effective config.
function Get-JavaConfig {
  $config = Get-AppConfig
  foreach ($key in @("JAVA__VERSIONS", "JAVA__DEFAULT")) {
    if (-not $config.ContainsKey($key)) { throw "No value for $key in application.properties or defaults.properties" }
  }
  return ConvertTo-JavaConfig -Versions $config["JAVA__VERSIONS"] -Default $config["JAVA__DEFAULT"] -LocalPaths ([string]$config["JAVA__LOCAL_PATHS"])
}

# Sort key that orders patch releases numerically: every digit group is
# zero-padded, so "17.0.20+101" sorts after "17.0.20+8" and "17.0.21+9"
# after both. The part before "+" (the version) is padded to a fixed number
# of groups before the build number is appended, so a Temurin respin "17.0.21.1+2"
# sorts after "17.0.21+9" (comparing all digit groups flat would put "+9"
# above ".1+2", the opposite of mise's own order).
function Get-VersionSortKey {
  param([Parameter(Mandatory)][string]$Version)
  $parts = $Version -split '\+', 2
  $main = @([regex]::Matches($parts[0], "\d+") | ForEach-Object { $_.Value })
  while ($main.Count -lt 8) { $main += "0" }
  $build = @(if ($parts.Count -gt 1) { [regex]::Matches($parts[1], "\d+") | ForEach-Object { $_.Value } })
  return (@($main + $build) | ForEach-Object { $_.PadLeft(10, "0") }) -join "."
}

# Runs an external program with stdout/stderr CAPTURED and a hard timeout
# (killed when it does not finish in time - same rule as every network call
# in this repo). Returns ExitCode/StdOut/StdErr. For short probes such as
# `java -version` / `mvn -v`; use Invoke-ExternalCommand when the program's
# own output should reach the console.
function Invoke-ProcessWithTimeout {
  param(
    [Parameter(Mandatory)][string]$FilePath,
    [string[]]$Arguments = @(),
    [int]$TimeoutSec = 30
  )
  $psi = [System.Diagnostics.ProcessStartInfo]::new($FilePath)
  foreach ($a in $Arguments) { $psi.ArgumentList.Add($a) }
  $psi.RedirectStandardOutput = $true
  $psi.RedirectStandardError = $true
  $psi.UseShellExecute = $false
  $psi.CreateNoWindow = $true
  $proc = [System.Diagnostics.Process]::Start($psi)
  $outTask = $proc.StandardOutput.ReadToEndAsync()
  $errTask = $proc.StandardError.ReadToEndAsync()
  if (-not $proc.WaitForExit($TimeoutSec * 1000)) {
    try { $proc.Kill($true) } catch { }
    throw "$FilePath $($Arguments -join ' ') did not finish within ${TimeoutSec}s and was killed"
  }
  $proc.WaitForExit()
  return [pscustomobject]@{ ExitCode = $proc.ExitCode; StdOut = $outTask.Result; StdErr = $errTask.Result }
}

# Major version from a JAVA_VERSION string: "1.8.0_402" -> 8, "21.0.2" -> 21,
# "25" -> 25, "17.0.1-ea" -> 17. Throws on anything else.
function ConvertTo-JavaMajor {
  param([Parameter(Mandatory)][string]$Version)
  if ($Version -match '^1\.(\d+)') { return [int]$Matches[1] }
  if ($Version -match '^(\d+)') { return [int]$Matches[1] }
  throw "Cannot read a Java major version from '$Version'"
}

# Describes a JDK home the user already has on disk (JAVA__LOCAL_PATHS entry).
# Validates bin/java(.exe) exists, then reads the version from
# <path>/release (JAVA_VERSION="...") and, when that file is missing or has no
# such line, from `bin/java -version` (stderr, with a timeout).
# Returns [pscustomobject]@{ Path; Major = [int]; FullVersion = [string] }.
function Get-LocalJdkInfo {
  param([Parameter(Mandatory)][string]$Path, [int]$TimeoutSec = 30)
  $p = $Path.Trim()
  if (-not (Test-Path -LiteralPath $p -PathType Container)) { throw "JDK path '$p' does not exist or is not a directory" }
  $exe = Join-Path $p "bin" ($IsWindows ? "java.exe" : "java")
  if (-not (Test-Path -LiteralPath $exe -PathType Leaf)) { throw "'$p' is not a JDK home: $exe not found" }

  $full = $null
  $release = Join-Path $p "release"
  if (Test-Path -LiteralPath $release -PathType Leaf) {
    $line = Select-String -LiteralPath $release -Pattern '^\s*JAVA_VERSION\s*=\s*"?([^"\r\n]+?)"?\s*$' | Select-Object -First 1
    if ($line) { $full = $line.Matches[0].Groups[1].Value.Trim() }
  }
  if (-not $full) {
    $run = Invoke-ProcessWithTimeout -FilePath $exe -Arguments @("-version") -TimeoutSec $TimeoutSec
    $text = $run.StdErr + "`n" + $run.StdOut
    if ($text -match 'version "([^"]+)"') { $full = $Matches[1] }
    else { throw "Could not read the Java version of '$p' (no JAVA_VERSION in $release and `java -version` printed: $($text.Trim()))" }
  }
  return [pscustomobject]@{ Path = $p; Major = (ConvertTo-JavaMajor -Version $full); FullVersion = $full }
}

# Turns the JAVA__LOCAL_PATHS entries into major -> info (string keys, so
# `.Contains("21")` works - integer keys of an ordered dictionary are read as
# positions). Throws when a JDK's major is not in JAVA__VERSIONS (that list
# stays the single source of truth) or when two paths are the same major.
function Resolve-LocalJdks {
  param([string[]]$Paths = @(), [Parameter(Mandatory)][int[]]$Versions)
  $map = [ordered]@{}
  foreach ($path in $Paths) {
    $info = Get-LocalJdkInfo -Path $path
    if ($Versions -notcontains $info.Major) {
      throw "JAVA__LOCAL_PATHS entry '$($info.Path)' is JDK $($info.FullVersion) (major $($info.Major)), but $($info.Major) is not in JAVA__VERSIONS ($($Versions -join ',')). Add $($info.Major) to JAVA__VERSIONS or remove the path."
    }
    if ($map.Contains("$($info.Major)")) {
      throw "JAVA__LOCAL_PATHS has two JDKs of major $($info.Major): '$($map["$($info.Major)"].Path)' and '$($info.Path)'. Keep one per major."
    }
    $map["$($info.Major)"] = $info
  }
  return $map
}

# Describes a Maven home the user already has on disk (MAVEN__LOCAL_PATH).
# Validates bin/mvn (Linux) / bin/mvn.cmd (Windows), then reads the version
# from lib/maven-core-<version>.jar and, when there is none, from
# `bin/mvn -v` (needs a JDK: JAVA_HOME or java on PATH).
# Returns [pscustomobject]@{ Path; Version }.
function Get-LocalMavenInfo {
  param([Parameter(Mandatory)][string]$Path, [int]$TimeoutSec = 60)
  $p = $Path.Trim()
  if (-not (Test-Path -LiteralPath $p -PathType Container)) { throw "Maven path '$p' does not exist or is not a directory" }
  $exe = Join-Path $p "bin" ($IsWindows ? "mvn.cmd" : "mvn")
  if (-not (Test-Path -LiteralPath $exe -PathType Leaf)) { throw "'$p' is not a Maven home: $exe not found" }

  $version = $null
  $lib = Join-Path $p "lib"
  if (Test-Path -LiteralPath $lib -PathType Container) {
    $jar = Get-ChildItem -LiteralPath $lib -File -Filter "maven-core-*.jar" | Select-Object -First 1
    if ($jar -and $jar.Name -match '^maven-core-(\d.*)\.jar$') { $version = $Matches[1] }
  }
  if (-not $version) {
    $run = Invoke-ProcessWithTimeout -FilePath $exe -Arguments @("-v") -TimeoutSec $TimeoutSec
    if (($run.StdOut + "`n" + $run.StdErr) -match 'Apache Maven (\d[^\s]*)') { $version = $Matches[1] }
    else { throw "Could not read the Maven version of '$p' (no lib/maven-core-*.jar and `mvn -v` printed: $(($run.StdOut + $run.StdErr).Trim())). mvn needs JAVA_HOME or java on PATH." }
  }
  return [pscustomobject]@{ Path = $p; Version = $version }
}

# Installed versions of a mise tool as reported by mise: objects with
# .version (e.g. "temurin-17.0.21+9", "local-21") and .install_path.
# RUST__VERSION / NODE__VERSION (application.properties, OPTIONAL): version
# pins, both an exact x.y.z; RUST__TARGETS: extra rustup targets, comma-separated. Returns the trimmed value, "" when absent/empty (= newest stable Rust /
# newest Node LTS, each pinned as that exact version), and throws on a malformed one. Same rules as prereq.
function Get-ToolVersionError {
  param([Parameter(Mandatory)][string]$Key, [AllowEmptyString()][string]$Value)
  $v = ([string]$Value).Trim()
  if (-not $v) { return $null }
  if ($Key -eq "RUST__VERSION" -and $v -notmatch '^[0-9]+\.[0-9]+\.[0-9]+$') { return "'$v' must be an exact Rust version like 1.101.0, or empty" }
  if ($Key -eq "NODE__VERSION" -and $v -notmatch '^[0-9]+\.[0-9]+\.[0-9]+$') { return "'$v' must be an exact Node.js version like 26.15.1, or empty" }
  if ($Key -eq "RUST__BUILD_TOOLS" -and $v -notmatch '^(?i:auto|msvc|gnu)$') { return "'$v' must be auto, msvc or gnu, or empty (= auto)" }
  if ($Key -eq "RUST__TARGETS" -and $v -notmatch '^[a-z0-9_.-]+(\s*,\s*[a-z0-9_.-]+)*$') { return "'$v' must be comma-separated rustup targets like aarch64-linux-android,x86_64-linux-android, or empty" }
  return $null
}
function Get-ToolVersionPin {
  param([Parameter(Mandatory)][ValidateSet("RUST__VERSION", "RUST__TARGETS", "RUST__BUILD_TOOLS", "NODE__VERSION")][string]$Key)
  $value = ([string](Get-AppConfig)[$Key]).Trim()
  $err = Get-ToolVersionError -Key $Key -Value $value
  if ($err) { throw "${Key} in application.properties: $err" }
  return $value
}

# True when the MSVC C++ build tools (link.exe from Visual Studio / Build
# Tools) are installed, found through vswhere. Without them a Rust
# *-pc-windows-msvc toolchain cannot link ("link.exe" on PATH is then often
# coreutils' or Git's `link`, which fails with "extra operand").
function Test-MsvcBuildTools {
  if (-not $IsWindows) { return $false }
  $vswhere = Join-Path ${env:ProgramFiles(x86)} "Microsoft Visual Studio" "Installer" "vswhere.exe"
  if (-not (Test-Path -LiteralPath $vswhere -PathType Leaf)) { return $false }
  $found = & $vswhere -products "*" -latest -requires "Microsoft.VisualStudio.Component.VC.Tools.x86.x64" -property installationPath 2>$null
  return [bool]("$found".Trim())
}

# True when the current Windows user is a member of the local
# Administrators group, elevated or not. With UAC the normal (filtered)
# token still carries BUILTIN\Administrators (S-1-5-32-544) as "Group used
# for deny only", which whoami.exe reports; .NET's WindowsIdentity.Groups
# leaves deny-only groups out, so it is not used. Reading the groups needs
# no elevation. System32's whoami.exe is called by path because Git's
# coreutils ship a different `whoami` that may come first on PATH.
function Test-UserIsAdministrator {
  if (-not $IsWindows) { return $false }
  $whoami = Join-Path $env:SystemRoot "System32" "whoami.exe"
  if (-not (Test-Path -LiteralPath $whoami -PathType Leaf)) { return $false }
  $result = Invoke-ProcessWithTimeout -FilePath $whoami -Arguments @("/groups", "/fo", "csv", "/nh") -TimeoutSec 30
  return [bool]($result.StdOut -match '"S-1-5-32-544"')
}

# What the rust stage does for C/C++ build tools, from RUST__BUILD_TOOLS
# (auto | msvc | gnu; empty = auto). Pure, fixture-tested. Returns
#   Flavor       msvc | gnu | host (Linux: the distro's compiler, nothing to do)
#   InstallMsvc  run the Visual Studio Build Tools installer (UAC prompt)
#   InstallMingw install the pinned WinLibs GCC for the gnu toolchain
#   Reason       one line for the log
# auto: MSVC already installed -> msvc; user is an administrator -> install
# MSVC; otherwise gnu + WinLibs. msvc: like auto but never falls back (not
# an administrator = error). gnu: always gnu + WinLibs, never MSVC.
function Get-RustBuildToolsPlan {
  param([AllowEmptyString()][string]$Mode, [bool]$IsWindowsHost = $IsWindows, [bool]$HasMsvc = $false, [bool]$IsAdmin = $false)
  $m = if ([string]::IsNullOrWhiteSpace($Mode)) { "auto" } else { $Mode.Trim().ToLowerInvariant() }
  if (@("auto", "msvc", "gnu") -notcontains $m) { throw "RUST__BUILD_TOOLS '$Mode' must be auto, msvc or gnu" }
  $plan = { param($f, $msvc, $mingw, $why) [pscustomobject]@{ Flavor = $f; InstallMsvc = $msvc; InstallMingw = $mingw; Reason = $why } }
  if (-not $IsWindowsHost) { return (& $plan "host" $false $false "not Windows: the host toolchain and the system C compiler are used") }
  if ($m -eq "gnu") { return (& $plan "gnu" $false $true "RUST__BUILD_TOOLS=gnu: GNU toolchain + WinLibs GCC") }
  if ($HasMsvc) { return (& $plan "msvc" $false $false "MSVC build tools found: MSVC toolchain") }
  if ($IsAdmin) { return (& $plan "msvc" $true $false "RUST__BUILD_TOOLS=${m} and this user is an administrator: installing the MSVC build tools (UAC prompt)") }
  if ($m -eq "msvc") { throw "RUST__BUILD_TOOLS=msvc but the MSVC build tools are not installed and this user is not an administrator (installing them needs admin). Use auto or gnu." }
  return (& $plan "gnu" $false $true "no MSVC build tools and no administrator rights: GNU toolchain + WinLibs GCC")
}

# Version of the installed Visual Studio (Build Tools) instance that has the
# MSVC C++ tools, as vswhere reports it (e.g. "18.11.6"), or "" when none.
function Get-MsvcBuildToolsVersion {
  if (-not $IsWindows) { return "" }
  $vswhere = Join-Path ${env:ProgramFiles(x86)} "Microsoft Visual Studio" "Installer" "vswhere.exe"
  if (-not (Test-Path -LiteralPath $vswhere -PathType Leaf)) { return "" }
  $found = & $vswhere -products "*" -latest -requires "Microsoft.VisualStudio.Component.VC.Tools.x86.x64" -property catalog_productDisplayVersion 2>$null
  return "$found".Trim()
}

# Installs the Visual Studio Build Tools with the C++ workload (MSVC,
# Windows SDK) through Microsoft's FIXED-VERSION bootstrapper
# (pins.psd1 MsvcBuildTools, version = RUST__MSVC_VERSION), ELEVATED:
# Windows shows a UAC prompt, and declining it throws. The download must
# match its pinned SHA-256 (Save-PinnedDownload) and carry a valid
# Authenticode signature from Microsoft Corporation. --passive shows
# progress without questions; the wait is bounded (exit 3010 = a reboot is
# needed to finish). Licensing: the Build Tools follow the Visual Studio
# license (see rust/README.md).
function Install-MsvcBuildTools {
  param([Parameter(Mandatory)][string]$DownloadsDir, [Parameter(Mandatory)]$Pin, [int]$TimeoutMin = 90)
  $dir = Join-Path $DownloadsDir "vs-buildtools-$($Pin.Version)"
  $exe = Save-PinnedDownload -Pin $Pin -DownloadsDir $dir -TimeoutSec 300 -Tag "rust"
  $sig = Get-AuthenticodeSignature -LiteralPath $exe
  if ($sig.Status -ne "Valid" -or "$($sig.SignerCertificate.Subject)" -notmatch 'O=Microsoft Corporation') {
    Remove-Item -LiteralPath $exe -Force -ErrorAction SilentlyContinue
    throw "vs_BuildTools.exe signature is not a valid Microsoft one (status $($sig.Status), signer '$($sig.SignerCertificate.Subject)') - not running it"
  }
  Write-Log -Tag "rust" -Message "Signature OK ($($sig.SignerCertificate.Subject)). Starting the installer ELEVATED - accept the UAC prompt (timeout ${TimeoutMin} min)."
  $installArgs = @("--passive", "--wait", "--norestart", "--nocache", "--add", "Microsoft.VisualStudio.Workload.VCTools", "--includeRecommended")
  $proc = Start-Process -FilePath $exe -ArgumentList $installArgs -Verb RunAs -PassThru
  if (-not $proc.WaitForExit($TimeoutMin * 60 * 1000)) {
    try { Stop-Process -Id $proc.Id -Force } catch { }
    throw "The Build Tools installer did not finish within $TimeoutMin minutes and was stopped"
  }
  $code = $proc.ExitCode
  if ($code -eq 3010) {
    Write-Log -Tag "rust" -Level "WARN" -Message "Build Tools installed; Windows needs a REBOOT to finish (exit code 3010)."
  } elseif ($code -ne 0) {
    throw "The Build Tools installer failed with exit code $code"
  }
  if (-not (Test-MsvcBuildTools)) { throw "The Build Tools installer finished (exit code $code) but vswhere does not find the C++ tools" }
  $installed = Get-MsvcBuildToolsVersion
  if ($installed -and $installed -ne $Pin.Version) {
    Write-Log -Tag "rust" -Level "WARN" -Message "MSVC build tools installed, but vswhere reports version $installed, not the pinned $($Pin.Key)=$($Pin.Version)"
  } else {
    Write-Log -Tag "rust" -Message "MSVC build tools $installed installed"
  }
}

# One entry of pins.psd1 (repo root) at the version its Key selects in the
# effective config (defaults.properties + application.properties; empty =
# the newest version listed). Returns Name, Key, Platform, Version, Url,
# Sha256. Throws when the version is not listed (no known hash), unless
# -AllowUnlisted (mise's self-update verifies signatures itself): then Url
# and Sha256 are $null. -Config / -Path are for tests.
function Get-Pin {
  param([Parameter(Mandatory)][string]$Name, [hashtable]$Config, [string]$Path, [switch]$AllowUnlisted)
  if (-not $Path) { $Path = Join-Path (Split-Path -Parent $PSScriptRoot) "pins.psd1" }
  $pins = Import-PowerShellDataFile -LiteralPath $Path
  if (-not $pins.ContainsKey($Name)) { throw "pins.psd1 has no '$Name' entry" }
  $entry = $pins[$Name]
  if (-not $entry.Key) { throw "pins.psd1 '$Name' has no Key (its <TOOL>__VERSION key in defaults.properties)" }
  if ($entry.Versions -isnot [hashtable] -or $entry.Versions.Count -eq 0) { throw "pins.psd1 '$Name' lists no Versions" }
  $platform = if ($entry.Platform) { [string]$entry.Platform } else { "all" }
  if (@("all", "windows", "linux") -notcontains $platform) { throw "pins.psd1 '$Name' has Platform '$platform' (expected all, windows or linux)" }
  foreach ($v in $entry.Versions.Keys) {
    $item = $entry.Versions[$v]
    if (-not $item.Url -or -not $item.Sha256) { throw "pins.psd1 '$Name' version $v needs Url and Sha256" }
    if ($item.Sha256 -notmatch '^[0-9a-fA-F]{64}$') { throw "pins.psd1 '$Name' version $v Sha256 is not a SHA-256 hex string" }
  }
  if (-not $Config) { $Config = Get-AppConfig }
  $key = [string]$entry.Key
  $version = ([string]$Config[$key]).Trim()
  $err = Get-VersionPinError -Value $version
  if ($err) { throw "${key}: $err" }
  if (-not $version) { $version = @($entry.Versions.Keys | Sort-Object { Get-VersionSortKey $_ })[-1] }
  $item = $entry.Versions[$version]
  if (-not $item -and -not $AllowUnlisted) {
    throw "$key=$version has no verified download in pins.psd1 (listed for ${Name}: $(@($entry.Versions.Keys) -join ', ')). Add that version's Url and Sha256 there, or set $key to a listed version"
  }
  return [pscustomobject]@{
    Name = $Name; Key = $key; Platform = $platform; Version = $version
    Url = $item ? [string]$item.Url : $null
    Sha256 = $item ? ([string]$item.Sha256).ToLowerInvariant() : $null
  }
}

# The version a pins.psd1 entry compares against, taken from a tool's
# `--version` output: Git for Windows "git version 2.56.1.windows.2" ->
# "2.56.1.2" (the PortableGit asset numbering), otherwise the first dotted
# number ("2026.12.9 windows-x64 (...)" -> "2026.12.9"). $null when none.
function ConvertTo-PinVersion {
  param([AllowEmptyString()][string]$Text)
  if ($Text -match '(\d+(?:\.\d+)+)\.windows\.(\d+)') { return "$($Matches[1]).$($Matches[2])" }
  if ($Text -match '(\d+(?:\.\d+)+)') { return $Matches[1] }
  return $null
}

# Downloads a pinned file into DownloadsDir and returns its path, only once
# its SHA-256 matches the pin. A cached file with the right hash is reused;
# the download goes to <file>.partial and is renamed only after the check,
# so an interrupted or tampered download never looks complete. A mismatch
# deletes the file and throws.
function Save-PinnedDownload {
  param([Parameter(Mandatory)]$Pin, [Parameter(Mandatory)][string]$DownloadsDir, [int]$TimeoutSec = 900, [string]$Tag = "common")
  New-Item -ItemType Directory -Force -Path $DownloadsDir | Out-Null
  $file = Join-Path $DownloadsDir (Split-Path -Leaf ([Uri]$Pin.Url).AbsolutePath)
  if ((Test-Path -LiteralPath $file) -and ((Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash.ToLowerInvariant() -eq $Pin.Sha256)) {
    Write-Log -Tag $Tag -Message "Using the cached, verified download $file"
    return $file
  }
  $partial = "$file.partial"
  Write-Log -Tag $Tag -Message "Downloading $($Pin.Name) $($Pin.Version): $($Pin.Url) (timeout ${TimeoutSec}s)"
  try {
    Invoke-WebRequest -Uri $Pin.Url -OutFile $partial -TimeoutSec $TimeoutSec -UseBasicParsing
  } catch {
    Remove-Item -LiteralPath $partial -Force -ErrorAction SilentlyContinue
    throw "Timed out or failed downloading $($Pin.Url) (offline? behind a proxy/firewall?): $($_.Exception.Message)"
  }
  $hash = (Get-FileHash -LiteralPath $partial -Algorithm SHA256).Hash.ToLowerInvariant()
  if ($hash -ne $Pin.Sha256) {
    Remove-Item -LiteralPath $partial -Force -ErrorAction SilentlyContinue
    throw "SHA-256 mismatch for $($Pin.Url): expected $($Pin.Sha256), got $hash - file deleted, nothing extracted"
  }
  Move-Item -LiteralPath $partial -Destination $file -Force
  Write-Log -Tag $Tag -Message "SHA-256 verified: $hash"
  return $file
}

# Downloads a pinned zip into DownloadsDir, verifies its SHA-256 and
# extracts it into DestDir. Idempotent: a cached download with the right
# hash is reused, and DestDir is left alone when its .devenv-sha256 marker
# already names this hash. A hash mismatch deletes the file and throws, so
# nothing unverified is ever extracted. Extraction goes to a temporary
# sibling first and is renamed into place, so an interrupted run never
# leaves a half-extracted DestDir that looks complete.
function Install-PinnedZip {
  param([Parameter(Mandatory)]$Pin, [Parameter(Mandatory)][string]$DestDir, [Parameter(Mandatory)][string]$DownloadsDir, [int]$TimeoutSec = 900, [string]$Tag = "common")
  $marker = Join-Path $DestDir ".devenv-sha256"
  if ((Test-Path -LiteralPath $marker) -and ((Get-Content -LiteralPath $marker -Raw).Trim() -eq $Pin.Sha256)) {
    Write-Log -Tag $Tag -Message "OK  $($Pin.Name) $($Pin.Version) already extracted in $DestDir"
    return
  }
  $file = Save-PinnedDownload -Pin $Pin -DownloadsDir $DownloadsDir -TimeoutSec $TimeoutSec -Tag $Tag
  $staging = "$DestDir.extracting"
  if (Test-Path -LiteralPath $staging) { Remove-Item -LiteralPath $staging -Recurse -Force }
  Write-Log -Tag $Tag -Message "Extracting into $DestDir"
  Add-Type -AssemblyName System.IO.Compression.FileSystem
  [System.IO.Compression.ZipFile]::ExtractToDirectory($file, $staging)
  if (Test-Path -LiteralPath $DestDir) { Remove-Item -LiteralPath $DestDir -Recurse -Force }
  Move-Item -LiteralPath $staging -Destination $DestDir
  Set-Content -LiteralPath $marker -Value $Pin.Sha256 -NoNewline
}

# The mise/rustup toolchain name for a Rust version: on Windows without the
# MSVC build tools the GNU toolchain (ships its own MinGW linker), otherwise
# the plain version (rustup's default host).
function Get-RustToolchainName {
  param([Parameter(Mandatory)][string]$Version, [bool]$IsWindowsHost = $IsWindows, [bool]$HasMsvc = $false)
  if ($IsWindowsHost -and -not $HasMsvc) { return "$Version-x86_64-pc-windows-gnu" }
  return $Version
}

# What the rust stage removes, given the wanted toolchain name:
#   Mise    - every mise rust install whose version is not the wanted name
#             (`mise uninstall` also uninstalls the rustup toolchain);
#   Rustup  - every numbered rustup toolchain (x.y.z-<triple>) left after that
#             which is not the wanted one. Channel toolchains (stable, beta,
#             nightly, nightly-<date>) are never planned: a project's
#             rust-toolchain.toml may need them.
# A plain wanted name (no triple, e.g. "1.101.0", the MSVC/host toolchain)
# matches rustup's "1.101.0-<host triple>", but never a Windows GNU one
# ("1.101.0-x86_64-pc-windows-gnu" / "-gnullvm"): that is the other flavour.
#   Conflicts - the Mise entries `mise use rust@<Wanted>` would take as
#             already satisfying the wanted name (mise matches a plain version
#             as a prefix: with "1.101.0-x86_64-pc-windows-gnu" installed,
#             `mise use rust@1.101.0` installs nothing and exports
#             RUSTUP_TOOLCHAIN=<the gnu one>, overriding `rustup default`).
#             They must be uninstalled BEFORE the use step.
function Get-RustCleanupPlan {
  param([string[]]$MiseVersions = @(), [string[]]$RustupToolchains = @(), [Parameter(Mandatory)][string]$Wanted)
  $isWanted = { param($n) $n -eq $Wanted -or ($Wanted -notmatch '-' -and $n -like "$Wanted-*" -and $n -notmatch '-pc-windows-gnu(llvm)?$') }
  $mise = @($MiseVersions | Where-Object { $_ -and -not (& $isWanted $_) })
  $conflicts = @($mise | Where-Object { $_ -like "$Wanted-*" })
  $rustup = @($RustupToolchains | Where-Object { $_ -match '^[0-9]+\.[0-9]+(\.[0-9]+)?-' -and -not (& $isWanted $_) })
  return [pscustomobject]@{ Mise = $mise; Conflicts = $conflicts; Rustup = $rustup }
}

function Get-MiseInstalled {
  param([Parameter(Mandatory)][string]$Tool)
  $json = & mise ls $Tool --installed --json
  if ($LASTEXITCODE -ne 0) { throw "mise ls $Tool --installed --json exited with code $LASTEXITCODE" }
  $text = ($json -join "`n").Trim()
  if (-not $text) { return @() }
  return @($text | ConvertFrom-Json)
}

# Throws when a JAVA__LOCAL_PATHS / MAVEN__LOCAL_PATH entry lies inside mise's
# own installs directory for that tool (the parent of the install_path of any
# entry in $Installed, from Get-MiseInstalled), either as given or via the final
# target when $Path is itself a link. Such a path (e.g. installs/java/temurin-21
# or a concrete temurin-21.0.x dir) would be linked as local-<N> and then
# deleted by the uninstall step ("superseded"), leaving a dangling link and a
# broken JAVA_HOME. With nothing installed there is nothing to compare against
# (and nothing that could be uninstalled), so it returns.
function Assert-OutsideMiseInstalls {
  param(
    [Parameter(Mandatory)][string]$Path,
    [AllowNull()]$Installed,
    [Parameter(Mandatory)][string]$Key
  )
  $first = @($Installed) | Where-Object { $_ -and $_.install_path } | Select-Object -First 1
  if (-not $first) { return }
  $toolDir = Get-NormalizedPathEntry (Split-Path -Parent ([string]$first.install_path))
  $candidates = @(Get-NormalizedPathEntry $Path)
  try {
    $target = [System.IO.Directory]::ResolveLinkTarget($Path, $true)
    if ($target) { $candidates += Get-NormalizedPathEntry $target.FullName }
  } catch { }
  $sep = [string][System.IO.Path]::DirectorySeparatorChar
  foreach ($c in $candidates) {
    if ($c -eq $toolDir -or $c.StartsWith($toolDir + $sep)) {
      throw "$Key entry '$Path' is inside mise's own install directory ($toolDir). Point it at a home outside mise's data dir (a mise-managed install would be uninstalled by this script and the link left dangling), or leave $Key empty to let mise manage it."
    }
  }
}

# Target of a junction/symlink, or $null when $Path is not a link. Windows
# junction targets can carry a "\\?\" prefix - removed so they compare.
function Get-LinkTarget {
  param([Parameter(Mandatory)][string]$Path)
  $item = Get-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
  if (-not $item -or -not $item.LinkType) { return $null }
  $target = [string](@($item.Target) | Select-Object -First 1)
  return $target -replace '^\\\\\?\\', ''
}

# Registers an existing directory as `<Tool>@<Version>` in mise
# (`mise link --force`: a junction on Windows, a symlink on Linux under
# <mise installs>/<tool>/<version>). Idempotent: when that version is already
# linked to $Path nothing is run (returns $false); a link to a different
# directory is replaced (returns $true). mise only ever creates/removes the
# link - the target directory is never touched (mise uninstall of a linked
# version removes the link only).
function Set-MiseLink {
  param(
    [Parameter(Mandatory)][string]$Tool,
    [Parameter(Mandatory)][string]$Version,
    [Parameter(Mandatory)][string]$Path,
    [string]$Tag = "common"
  )
  $existing = Get-MiseInstalled -Tool $Tool | Where-Object { $_.version -eq $Version } | Select-Object -First 1
  if ($existing) {
    $current = Get-LinkTarget -Path $existing.install_path
    if ($current -and (Get-NormalizedPathEntry $current) -eq (Get-NormalizedPathEntry $Path)) {
      Write-Log -Tag $Tag -Message "$Tool@$Version already linked to $Path - skipping"
      return $false
    }
    Write-Log -Tag $Tag -Message "$Tool@$Version currently points at '$current' - relinking to $Path"
  }
  Invoke-ExternalCommand -Exe "mise" -Arguments @("link", "--force", "$Tool@$Version", $Path) -Label "mise link --force $Tool@$Version $Path"
  return $true
}

# --- TLS chains behind SSL inspection (azure-cli/kubectl trust-corporate-ca.ps1) ---

function Import-PemCertificates {
  param([Parameter(Mandatory)][string]$Path)
  $collection = [System.Security.Cryptography.X509Certificates.X509Certificate2Collection]::new()
  $collection.ImportFromPemFile($Path)
  return @($collection)
}

# The chain a TLS endpoint presents, as .NET builds it (Windows store +
# what the server sent), leaf first. Goes through the system proxy, like
# az and kubectl. A C# helper because the validation callback runs on a
# thread with no PowerShell runspace. Every certificate is accepted: this
# only LOOKS at the chain, nothing is trusted because of it.

# Target: a host name (https://<host>/) or a full https URL (an AKS API
# server, with port).
# -NoProxy connects directly (TCP + TLS to the host), the way Go tools such as
# kubectl do when HTTPS_PROXY is not set. Default: .NET's proxy resolution
# (HTTPS_PROXY env var, else the Windows/system proxy, like the browser).
function Get-TlsChain {
  param([Parameter(Mandatory)][string]$Target, [int]$TimeoutSec = 20, [switch]$NoProxy)
  # Compiled on first use only: every install script dot-sources this file.
  # (The here-string terminator must stay at column 0.)
  if (-not ("DevEnv.TlsChainProbe2" -as [type])) {
    Add-Type -TypeDefinition @"
using System;
using System.Linq;
using System.Net.Http;
using System.Security.Cryptography.X509Certificates;
namespace DevEnv {
  public static class TlsChainProbe2 {
    public static X509Certificate2[] Get(string url, int timeoutSec, bool useProxy) {
      X509Certificate2[] result = null;
      var handler = new HttpClientHandler();
      handler.UseProxy = useProxy;
      handler.ServerCertificateCustomValidationCallback = (req, cert, chain, errors) => {
        if (chain != null && chain.ChainElements.Count > 0) {
          result = chain.ChainElements.Cast<X509ChainElement>().Select(e => new X509Certificate2(e.Certificate)).ToArray();
        } else if (cert != null) {
          result = new[] { new X509Certificate2(cert) };
        }
        return true;
      };
      using (var client = new HttpClient(handler) { Timeout = TimeSpan.FromSeconds(timeoutSec) }) {
        try { client.GetAsync(url).GetAwaiter().GetResult().Dispose(); }
        catch (Exception) { if (result == null) throw; }
      }
      return result;
    }
  }
}
"@
  }
  $url = $Target -match '^https://' ? $Target : "https://$Target/"
  return @([DevEnv.TlsChainProbe2]::Get($url, $TimeoutSec, -not $NoProxy))
}

# Pure decision, tested with fixtures: from one chain (leaf first, root
# last) and the thumbprints already trusted (az's certifi bundle), the
# certificates to add. Empty when the root is already trusted (no SSL
# inspection on that host).
function Get-MissingChainCertificates {
  param(
    [Parameter(Mandatory)][object[]]$Chain,
    [Parameter(Mandatory)][AllowEmptyCollection()][System.Collections.Generic.HashSet[string]]$TrustedThumbprints
  )
  if ($Chain.Count -lt 2) { return @($Chain | Where-Object { -not $TrustedThumbprints.Contains($_.Thumbprint) }) }
  $rootCert = $Chain[-1]
  if ($TrustedThumbprints.Contains($rootCert.Thumbprint)) { return @() }
  return @($Chain[1..($Chain.Count - 1)] | Where-Object { -not $TrustedThumbprints.Contains($_.Thumbprint) })
}

# Throws unless every required application.properties value is filled in: the
# current OS section's DOWNLOADS_DIR/INSTALL_DIR/BACKUP_DIR plus GIT__NAME and
# GIT__EMAIL (the email must contain "@"), GIT__SSL_VERIFY (true|false) and JAVA__VERSIONS/JAVA__DEFAULT
# (numeric list, default inside it). main.ps1 calls this first, so a
# hand-edited file cannot skip what prereq.ps1/prereq.sh ask for. The error
# lists every missing/empty/invalid key.
function Test-AppConfigComplete {
  $section = $null
  if ($IsWindows) { $section = "WINDOWS" }
  if ($IsLinux) { $section = "LINUX" }
  if (-not $section) { throw "Unsupported OS: only Windows and Linux are supported." }

  $layers = Get-AppConfigLayers
  $config = $layers.Effective
  $localConfig = $layers.Local
  $keys = @("${section}__DOWNLOADS_DIR", "${section}__INSTALL_DIR", "${section}__BACKUP_DIR", "GIT__NAME", "GIT__EMAIL", "GIT__SSL_VERIFY", "JAVA__VERSIONS", "JAVA__DEFAULT")
  # Only this OS's block + GIT__* are required. The other OS's keys are
  # ignored (a warning, not an error); prereq removes them when it saves.
  $otherPrefix = if ($section -eq "WINDOWS") { "LINUX__" } else { "WINDOWS__" }
  $otherKeys = @($localConfig.Keys | Where-Object { $_.StartsWith($otherPrefix) } | Sort-Object)
  if ($otherKeys.Count -gt 0) {
    Write-Log -Tag "bootstrap" -Level "WARN" -Message "application.properties still has $otherPrefix keys ($($otherKeys -join ', ')) for the other OS - they are ignored here; the next interactive prereq run removes them."
  }
  if ($localConfig.Contains("CORPORATE__RESTRICTED")) {
    Write-Log -Tag "bootstrap" -Level "WARN" -Message "application.properties: CORPORATE__RESTRICTED is no longer used (it only controlled WezTerm, which this repo no longer installs) and is ignored; the next interactive prereq run removes it."
  }
  if ([string]$localConfig["YAZI__SHORTCUTS"]) {
    Write-Log -Tag "bootstrap" -Level "WARN" -Message "application.properties: YAZI__SHORTCUTS was renamed to FOLDER__SHORTCUTS and is ignored - rename the key to keep your shortcuts."
  }
  $bad = @()
  foreach ($key in $keys) {
    $value = $config[$key]
    if ([string]::IsNullOrWhiteSpace($value)) { $bad += "$key (missing or empty)"; continue }
    if ($key -eq "GIT__EMAIL" -and $value -notmatch '@') { $bad += "$key (must contain '@')" }
    if ($key -eq "GIT__SSL_VERIFY" -and $value.Trim() -notmatch '^(?i:true|false)$') { $bad += "$key (must be true or false)" }
  }
  # JAVA__VERSIONS / JAVA__DEFAULT: when both are present, validate them
  # together (numeric list, default inside it).
  if ($config["JAVA__VERSIONS"] -and $config["JAVA__DEFAULT"]) {
    try { $null = ConvertTo-JavaConfig -Versions $config["JAVA__VERSIONS"] -Default $config["JAVA__DEFAULT"] }
    catch { $bad += "JAVA__VERSIONS/JAVA__DEFAULT ($($_.Exception.Message))" }
  }
  # JAVA__LOCAL_PATHS / MAVEN__LOCAL_PATH / FOLDER__SHORTCUTS (and the RUST__/NODE__ pins,
  # below) are the OPTIONAL keys: absent
  # or empty is fine (the tool is downloaded instead). When set, every path
  # must be an existing JDK / Maven home. Which major a JDK is (and that it
  # is in JAVA__VERSIONS) is checked later, by java/install.ps1.
  $javaExe = $IsWindows ? "java.exe" : "java"
  foreach ($p in @(ConvertTo-LocalPathList -Value ([string]$config["JAVA__LOCAL_PATHS"]))) {
    if (-not (Test-Path -LiteralPath (Join-Path $p "bin" $javaExe) -PathType Leaf)) { $bad += "JAVA__LOCAL_PATHS ('$p' is not an existing JDK home: bin/$javaExe not found)" }
  }
  $mvnExe = $IsWindows ? "mvn.cmd" : "mvn"
  foreach ($p in @(ConvertTo-LocalPathList -Value ([string]$config["MAVEN__LOCAL_PATH"]))) {
    if (-not (Test-Path -LiteralPath (Join-Path $p "bin" $mvnExe) -PathType Leaf)) { $bad += "MAVEN__LOCAL_PATH ('$p' is not an existing Maven home: bin/$mvnExe not found)" }
  }
  # FOLDER__SHORTCUTS is optional too: absent or empty is fine. When set, only
  # the SHAPE of each path is validated (existence is yazi/install.ps1's
  # business: a missing folder is skipped with a WARN there).
  foreach ($p in @(ConvertTo-LocalPathList -Value ([string]$config["FOLDER__SHORTCUTS"]))) {
    $shapeError = Get-ShortcutPathShapeError -Path $p
    if ($shapeError) { $bad += "FOLDER__SHORTCUTS ($shapeError)" }
  }
  # <TOOL>__VERSION pins are optional (empty = latest); RUST__VERSION /
  # NODE__VERSION are checked below with their own rules.
  foreach ($key in @($config.Keys | Where-Object { Test-VersionPinKey -Key $_ } | Sort-Object)) {
    $err = Get-VersionPinError -Value $config[$key]
    if ($err) { $bad += "$key ($err)" }
  }
  # The pins.psd1 downloads that apply to this OS: their <TOOL>__VERSION key must
  # name a version listed there (with its hash), checked now rather than
  # half-way through a run. SelfUpdates entries (mise) accept any version.
  $pinsPath = Join-Path (Split-Path -Parent $PSScriptRoot) "pins.psd1"
  if (Test-Path -LiteralPath $pinsPath) {
    $pinData = Import-PowerShellDataFile -LiteralPath $pinsPath
    foreach ($name in @($pinData.Keys | Sort-Object)) {
      $platform = [string]$pinData[$name].Platform
      if ($pinData[$name].SelfUpdates -or ($platform -eq "windows" -and -not $IsWindows) -or ($platform -eq "linux" -and -not $IsLinux)) { continue }
      try { $null = Get-Pin -Name $name -Config $config -Path $pinsPath } catch { $bad += "$($pinData[$name].Key) ($($_.Exception.Message))" }
    }
  }
  foreach ($key in @($layers.Local.Keys | Where-Object { (Test-VersionPinKey -Key $_) -and -not $layers.Defaults.ContainsKey($_) })) {
    Write-Log -Tag "bootstrap" -Level "WARN" -Message "application.properties: $key is not a known pin (no such key in defaults.properties) and is ignored - check the spelling."
  }
  # <TOOL>__INSTALL switches: true or false, case-insensitive.
  foreach ($key in @($config.Keys | Where-Object { Test-InstallKey -Key $_ } | Sort-Object)) {
    if (([string]$config[$key]).Trim() -notmatch '^(?i:true|false)$') { $bad += "$key (must be true or false)" }
  }
  foreach ($key in @($layers.Local.Keys | Where-Object { (Test-InstallKey -Key $_) -and -not $layers.Defaults.ContainsKey($_) })) {
    Write-Log -Tag "bootstrap" -Level "WARN" -Message "application.properties: $key is not a known install switch (no such key in defaults.properties) and is ignored - check the spelling."
  }
  foreach ($key in @($layers.Local.Keys | Where-Object { $_ -clike "VERSION__*" })) {
    Write-Log -Tag "bootstrap" -Level "WARN" -Message "application.properties: $key is ignored - pins are now named <TOOL>__VERSION (e.g. VERSION__FD -> FD__VERSION, see defaults.properties). Rename it, or re-run prereq to rewrite the file."
  }
  # application-sample.properties must list exactly the keys of defaults.properties.
  $samplePath = Join-Path (Split-Path -Parent $PSScriptRoot) "application-sample.properties"
  if (Test-Path -LiteralPath $samplePath) {
    $sampleKeys = @(Get-Content -LiteralPath $samplePath | ForEach-Object { if ($_ -match '^\s*#?\s*([A-Z0-9_]+__[A-Z0-9_]+)\s*=') { $Matches[1] } } | Sort-Object -Unique)
    $missing = @($layers.Defaults.Keys | Where-Object { $sampleKeys -notcontains $_ } | Sort-Object)
    $extra = @($sampleKeys | Where-Object { -not $layers.Defaults.ContainsKey($_) })
    if ($missing.Count -or $extra.Count) {
      Write-Log -Tag "bootstrap" -Level "WARN" -Message "application-sample.properties is out of sync with defaults.properties (missing: $($missing -join ', '); not in defaults: $($extra -join ', '))."
    }
  }
  foreach ($key in @("RUST__VERSION", "RUST__TARGETS", "RUST__BUILD_TOOLS", "NODE__VERSION")) {
    $err = Get-ToolVersionError -Key $key -Value ([string]$config[$key])
    if ($err) { $bad += "$key ($err)" }
  }
  if ($bad.Count -gt 0) {
    $path = Join-Path (Split-Path -Parent $PSScriptRoot) "application.properties"
    throw "$path is incomplete - fill in: $($bad -join ', '). Re-run prereq.ps1 (Windows) / prereq.sh (Linux) to be asked for them, or set them in that file by hand (every key and its default: defaults.properties)."
  }
}

# Resolves where downloaded archives, extracted tools and config backups
# live, from the current OS's section of application.properties
# (WINDOWS__DOWNLOADS_DIR/INSTALL_DIR/BACKUP_DIR or the LINUX__ equivalents)
# - the single source of truth, so no script hardcodes ".local/downloads"
# or ".local/opt". Each value is either an absolute path for this OS or a
# fragment relative to home (see Resolve-ConfiguredPath). Creates the three
# directories if they don't exist yet.
function Get-BootstrapPaths {
  $homeDir = Get-HomeDir
  $section = $null
  if ($IsWindows) { $section = "WINDOWS" }
  if ($IsLinux) { $section = "LINUX" }
  if (-not $section) { throw "Unsupported OS: only Windows and Linux are supported." }

  $config = Get-AppConfig
  $resolved = @{}
  foreach ($name in @("DOWNLOADS_DIR", "INSTALL_DIR", "BACKUP_DIR")) {
    $key = "${section}__$name"
    if (-not $config.ContainsKey($key) -or [string]::IsNullOrWhiteSpace($config[$key])) {
      throw "No value for $key in application.properties or defaults.properties"
    }
    $resolved[$name] = Resolve-ConfiguredPath -Value $config[$key] -HomeDir $homeDir -KeyName $key
  }

  $downloadsDir = $resolved["DOWNLOADS_DIR"]
  $installDir = $resolved["INSTALL_DIR"]
  $backupDir = $resolved["BACKUP_DIR"]

  New-Item -ItemType Directory -Force -Path $downloadsDir | Out-Null
  New-Item -ItemType Directory -Force -Path $installDir | Out-Null
  New-Item -ItemType Directory -Force -Path $backupDir | Out-Null

  Write-Log -Message "DownloadsDir: $downloadsDir"
  Write-Log -Message "InstallDir:   $installDir"
  Write-Log -Message "BackupDir:    $backupDir"

  return [pscustomobject]@{
    DownloadsDir = $downloadsDir
    InstallDir   = $installDir
    BackupDir    = $backupDir
  }
}

# Persists a directory to the user's PATH and to the current session.
#   Windows: HKCU\Environment (registry), never the machine-wide PATH.
#   Linux:   ~/.profile and ~/.bashrc (idempotent), same spirit - user-scope
#            only, no /etc/environment, no sudo.
#
# Windows entries are compared NORMALIZED (Get-NormalizedPathEntry), so
# "C:\x\bin", "C:\x\bin\" and "C:\x/bin" count as the same directory. An
# earlier exact-string comparison let each spelling in, which is how the
# user PATH ended up with three copies of ~/.local/bin.
function Add-UserPath {
  param([Parameter(Mandatory)][string]$Dir)

  Write-Log -Message "Add-UserPath: $Dir"

  if ($IsWindows) {
    $parts = Get-UserPathEntries
    $target = Get-NormalizedPathEntry $Dir
    if (-not ($parts | Where-Object { (Get-NormalizedPathEntry $_) -eq $target })) {
      Set-UserPathEntries -Entries (@($parts) + $Dir)
      Write-Log -Message "-> written to HKCU\Environment\Path"
    } else {
      Write-Log -Message "-> already present in HKCU\Environment\Path"
    }
    if (-not (($env:Path -split ";") | Where-Object { $_ -and (Get-NormalizedPathEntry $_) -eq $target })) {
      $env:Path = "$env:Path;$Dir"
    }
  }
  if ($IsLinux) {
    if (($env:Path -split ":") -notcontains $Dir) {
      $env:Path = "$env:Path`:$Dir"
    }
    foreach ($rc in @("$HOME/.profile", "$HOME/.bashrc")) {
      if (-not (Test-Path $rc)) { New-Item -ItemType File -Path $rc -Force | Out-Null }
      $marker = "PATH=`"`$PATH:$Dir`""
      if (-not (Select-String -Path $rc -Pattern ([regex]::Escape($marker)) -Quiet -ErrorAction SilentlyContinue)) {
        Add-Content -Path $rc -Value "`nexport PATH=`"`$PATH:$Dir`""
        Write-Log -Message "-> appended to $rc"
      } else {
        Write-Log -Message "-> already present in $rc"
      }
    }
  }
}

# Canonical form of a path for comparisons: full path, no trailing
# separator. On Windows also: environment variables expanded, "/" turned
# into "\", lowercased (Windows paths are case-insensitive). Linux paths
# are case-sensitive and "\" is a valid file name character there, so they
# are left alone.
function Get-NormalizedPathEntry {
  param([Parameter(Mandatory)][AllowEmptyString()][string]$Entry)
  if (-not $Entry.Trim()) { return "" }
  if ($IsWindows) {
    $expanded = [Environment]::ExpandEnvironmentVariables($Entry.Trim()) -replace "/", "\"
    try { $expanded = [System.IO.Path]::GetFullPath($expanded) } catch { }
    return $expanded.TrimEnd("\").ToLowerInvariant()
  }
  $full = $Entry.Trim()
  try { $full = [System.IO.Path]::GetFullPath($full) } catch { }
  return ($full.Length -gt 1) ? $full.TrimEnd("/") : $full
}

# Windows only. The user PATH entries exactly as stored, WITHOUT expanding
# %VARIABLES% (the Environment API expands them, and writing that back
# would replace e.g. %USERPROFILE% with a fixed path).
function Get-UserPathEntries {
  $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey("Environment")
  try {
    $raw = $key.GetValue("Path", "", [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
  } finally {
    $key.Close()
  }
  return @($raw -split ";" | Where-Object { $_.Trim() })
}

# Windows only. Writes the user PATH back, keeping it REG_EXPAND_SZ so
# %VARIABLES% keep working, then broadcasts WM_SETTINGCHANGE (via a no-op
# Environment API write) so new processes see the change without a logoff.
function Set-UserPathEntries {
  param([Parameter(Mandatory)][AllowEmptyCollection()][string[]]$Entries)
  $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey("Environment", $true)
  try {
    $key.SetValue("Path", ($Entries -join ";"), [Microsoft.Win32.RegistryValueKind]::ExpandString)
  } finally {
    $key.Close()
  }
  [Environment]::SetEnvironmentVariable("DEVENV_PATH_REFRESH", $null, "User")
}

# True if $Source and $Target are files with identical content (compared
# by hash) or directories whose files all match (same relative paths, same
# hashes). False if $Target doesn't exist, or differs in any way. Used by
# Sync-DotLink to decide whether a link needs (re)deploying at all.
#
# -Force / -LiteralPath everywhere on purpose: on Linux EVERY target this
# repo deploys is a dotfile (~/.gitconfig, ~/.config/...), and PowerShell
# treats a leading-dot name as "hidden" - so a bare `Get-Item ~/.gitconfig`
# throws "Could not find item" and a bare `Get-ChildItem -Recurse` silently
# skips every dotfile inside a synced folder. Test-Path still finds hidden
# items without -Force; Get-Item / Get-ChildItem do not.
function Test-DotLinkUpToDate {
  param(
    [Parameter(Mandatory)][string]$Source,
    [Parameter(Mandatory)][string]$Target
  )
  if (-not (Test-Path -LiteralPath $Target)) { return $false }

  $sourceIsDir = (Get-Item -Force -LiteralPath $Source).PSIsContainer
  $targetIsDir = (Get-Item -Force -LiteralPath $Target).PSIsContainer
  if ($sourceIsDir -ne $targetIsDir) { return $false }

  if (-not $sourceIsDir) {
    return (Get-FileHash -LiteralPath $Source).Hash -eq (Get-FileHash -LiteralPath $Target).Hash
  }

  $sourceFiles = @(Get-ChildItem -Path $Source -Recurse -File -Force)
  $targetFiles = @(Get-ChildItem -Path $Target -Recurse -File -Force)
  if ($sourceFiles.Count -ne $targetFiles.Count) { return $false }

  foreach ($sf in $sourceFiles) {
    $relative = $sf.FullName.Substring($Source.Length).TrimStart('\', '/')
    $tf = Join-Path $Target $relative
    if (-not (Test-Path -LiteralPath $tf)) { return $false }
    if ((Get-FileHash -LiteralPath $sf.FullName).Hash -ne (Get-FileHash -LiteralPath $tf).Hash) { return $false }
  }
  return $true
}

# Deploys ONE config file/folder by COPYING (not symlinking) $Source onto
# $Target (accepts "~/..." - expanded against the current OS's home dir).
# Every tool's install.ps1 calls this directly for whatever config it owns
# - there's no repo-wide manifest of links to auto-discover, each script
# just declares its own.
#
# Copying, not symlinking: a real symlink needs either Windows Developer
# Mode (itself needs admin to turn on) or same-volume hard links/junctions
# (which fail the moment the dotfiles repo and $HOME are on different
# drives - an ordinary setup, not an edge case). Copying works everywhere
# with no admin and across drives, at the cost of live sync: editing a
# tracked file in this repo needs another Sync-DotLink call (i.e. another
# bootstrap run) to reach the deployed copy.
#
# Behavior per call:
#   - Target missing entirely -> just copy, nothing to back up.
#   - Target already matches Source (Test-DotLinkUpToDate) -> skip
#     entirely, so re-running this on an unchanged repo doesn't churn out
#     a fresh backup and a fresh copy every single time.
#   - Target exists and differs -> back it up to
#     <BackupDir>/<timestamp>/<same relative path under home> first (never
#     silently discard whatever was actually there, whether that's the
#     user's own pre-existing file or a stale previous deploy from before
#     the repo's tracked version changed), then copy the current source
#     over it.
function Sync-DotLink {
  param(
    [Parameter(Mandatory)][string]$Source,
    [Parameter(Mandatory)][string]$Target,
    [Parameter(Mandatory)][string]$BackupDir
  )

  $homeDir = Get-HomeDir

  # Call sites write $Target as "~/some/relative/path" using "/" regardless
  # of OS (it reads better than picking a separator per call site) - so
  # normalize to this OS's separator before Join-Path, otherwise Windows
  # ends up with a backslash home dir plus a literal "/" splice.
  $resolvedTarget = $Target
  if ($Target.StartsWith("~")) {
    $relative = ($Target.Substring(1).TrimStart('/', '\')) -replace '[\\/]', [System.IO.Path]::DirectorySeparatorChar
    $resolvedTarget = Join-Path $homeDir $relative
  }

  if (-not (Test-Path -LiteralPath $Source)) {
    Write-Log -Level "WARN" -Message "Sync-DotLink source $Source does not exist - skipping"
    return
  }

  if (Test-DotLinkUpToDate -Source $Source -Target $resolvedTarget) {
    Write-Log -Message "$resolvedTarget already matches $Source - skipping"
    return
  }

  if (Test-Path -LiteralPath $resolvedTarget) {
    $timestamp = Get-Date -Format "yyyyMMdd-HHmmss"
    # Mirrors $resolvedTarget's path under $homeDir into <BackupDir>/<timestamp>/...
    # so a backup's location tells you where it came from. Some callers
    # (e.g. neovim/install.ps1, via $env:XDG_CONFIG_HOME) pass an
    # already-resolved Target that isn't guaranteed to live under $homeDir -
    # Substring would throw or produce a nonsense path in that case, so fall
    # back to just the leaf name instead of assuming the prefix matches.
    $relative = $resolvedTarget.StartsWith($homeDir) ? $resolvedTarget.Substring($homeDir.Length).TrimStart('/', '\') : (Split-Path -Leaf $resolvedTarget)
    $backupPath = Join-Path $BackupDir $timestamp $relative
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $backupPath) | Out-Null
    Write-Log -Message "Backing up existing $resolvedTarget -> $backupPath"
    Move-Item -Path $resolvedTarget -Destination $backupPath -Force
  }

  New-Item -ItemType Directory -Force -Path (Split-Path -Parent $resolvedTarget) | Out-Null
  Write-Log -Message "Copying $Source -> $resolvedTarget"
  Copy-Item -Path $Source -Destination $resolvedTarget -Recurse -Force
}

# Sets a few top-level keys in a JSON settings file the user also edits by
# hand (VS Code / RSCode settings.json), unlike Sync-DotLink, which owns the
# whole file. Keys not in $Values are kept. JSONC (comments, trailing
# commas) is read fine by pwsh7, but the rewrite drops comments, so the
# file is rewritten only when a value differs, and backed up first to
# <BackupDir>/<timestamp>/<path under home> (as Sync-DotLink does).
# A file that does not parse is left untouched with a WARN.
# Returns $true when the file holds the values afterwards.
function Set-JsonSettingValues {
  param(
    [Parameter(Mandatory)][string]$Path,
    [Parameter(Mandatory)][System.Collections.IDictionary]$Values,
    [Parameter(Mandatory)][string]$BackupDir,
    [Parameter(Mandatory)][string]$Tag
  )
  $settings = [ordered]@{}
  if (Test-Path $Path) {
    $raw = Get-Content -Path $Path -Raw
    if (-not [string]::IsNullOrWhiteSpace($raw)) {
      try {
        $settings = $raw | ConvertFrom-Json -AsHashtable -Depth 64
      } catch {
        Write-Log -Tag $Tag -Level "WARN" -Message "$Path does not parse ($($_.Exception.Message)) - left untouched; set $(@($Values.Keys) -join ', ') by hand"
        return $false
      }
    }
  }

  $changed = @()
  foreach ($key in $Values.Keys) {
    $want = ConvertTo-Json -InputObject $Values[$key] -Compress -Depth 64
    $have = if ($settings.Contains($key)) { ConvertTo-Json -InputObject $settings[$key] -Compress -Depth 64 } else { $null }
    if ($have -ne $want) {
      $settings[$key] = $Values[$key]
      $changed += $key
    }
  }
  if ($changed.Count -eq 0) {
    Write-Log -Tag $Tag -Message "OK $Path already has $(@($Values.Keys) -join ', ')"
    return $true
  }

  if (Test-Path $Path) {
    $relative = [System.IO.Path]::GetRelativePath((Get-HomeDir), $Path)
    if ($relative.StartsWith("..") -or [System.IO.Path]::IsPathRooted($relative)) { $relative = Split-Path -Leaf $Path }
    $backupPath = Join-Path $BackupDir (Get-Date -Format "yyyyMMdd-HHmmss") $relative
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $backupPath) | Out-Null
    Copy-Item -Path $Path -Destination $backupPath -Force
    Write-Log -Tag $Tag -Message "Backed up $Path -> $backupPath (comments are not kept by the rewrite)"
  } else {
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $Path) | Out-Null
  }
  [System.IO.File]::WriteAllText($Path, ($settings | ConvertTo-Json -Depth 64), [System.Text.UTF8Encoding]::new($false))
  Write-Log -Tag $Tag -Message "SET $($changed -join ', ') in $Path"
  return $true
}

# Java extensions for VS Code-family editors (vscode/, rscode/). All five
# are on the VS Code Marketplace and on Open VSX (RSCode's gallery).
$script:EditorJavaExtensions = @(
  "redhat.java",
  "vscjava.vscode-maven",
  "vscjava.vscode-java-debug",
  "vscjava.vscode-java-test",
  "vscjava.vscode-java-dependency"
)

# Installed JDK majors, ascending: @{ Major = 21; Path = <link> }. Mirrors
# neovim/config/lua/plugins/java.lua: mise's per-major links `temurin-<N>`
# and `local-<N>` under <mise data>/installs/java (MISE_DATA_DIR, else
# XDG_DATA_HOME/mise, else ~/.local/share/mise), `local-<N>` wins for its
# major, and an entry counts only when bin/java(.exe) exists through it.
function Get-InstalledJdks {
  $data = $env:MISE_DATA_DIR
  if (-not $data) {
    $data = if ($env:XDG_DATA_HOME) { Join-Path $env:XDG_DATA_HOME "mise" } else { Join-Path (Get-HomeDir) ".local" "share" "mise" }
  }
  $dir = Join-Path $data "installs" "java"
  if (-not (Test-Path $dir)) { return @() }
  $exe = if ($IsWindows) { "java.exe" } else { "java" }
  $byMajor = @{}
  foreach ($entry in Get-ChildItem -Path $dir -Directory) {
    if ($entry.Name -notmatch '^(temurin|local)-(\d+)$') { continue }
    $kind = $Matches[1]
    $major = [int]$Matches[2]
    if (-not (Test-Path (Join-Path $entry.FullName "bin" $exe))) { continue }
    if ($byMajor.ContainsKey($major) -and $kind -ne "local") { continue }
    $byMajor[$major] = @{ Major = $major; Path = $entry.FullName }
  }
  return @($byMajor.Keys | Sort-Object | ForEach-Object { $byMajor[$_] })
}

# The redhat.java settings this repo owns, from the installed JDKs: every
# major as a runtime (JavaSE-1.8 for 8), the default = the one JAVA_HOME
# points at (else the highest); jdtls on the highest JDK >= 21 (when none,
# the key is left out and redhat.java uses its embedded JRE); jdtls heap from
# JDTLS_XMX (default 1G, as in Neovim) on vscode-java's default JVM flags;
# LightWeight launch mode (syntax only, no Maven import, until "Switch to
# Standard Mode"); Red Hat telemetry off.
function Get-EditorJavaSettings {
  $settings = [ordered]@{
    "java.server.launchMode"   = "LightWeight"
    "redhat.telemetry.enabled" = $false
  }
  $xmx = if ($env:JDTLS_XMX) { $env:JDTLS_XMX } else { "1G" }
  $settings["java.jdt.ls.vmargs"] = "-XX:+UseParallelGC -XX:GCTimeRatio=4 -XX:AdaptiveSizePolicyWeight=90 -Dsun.zip.disableMemoryMapping=true -Xmx$xmx -Xms100m -Xlog:disable"

  $jdks = @(Get-InstalledJdks)
  if ($jdks.Count -eq 0) { return $settings }
  $defaultMajor = $jdks[-1].Major
  if ($env:JAVA_HOME) {
    $javaHome = [System.IO.Path]::GetFullPath($env:JAVA_HOME).TrimEnd('\', '/')
    $match = $jdks | Where-Object { [System.IO.Path]::GetFullPath($_.Path).TrimEnd('\', '/') -eq $javaHome } | Select-Object -First 1
    if ($match) { $defaultMajor = $match.Major }
  }
  $settings["java.configuration.runtimes"] = @($jdks | ForEach-Object {
      $runtime = [ordered]@{
        name = if ($_.Major -eq 8) { "JavaSE-1.8" } else { "JavaSE-$($_.Major)" }
        path = $_.Path
      }
      if ($_.Major -eq $defaultMajor) { $runtime["default"] = $true }
      $runtime
    })
  $launcher = $jdks | Where-Object { $_.Major -ge 21 } | Select-Object -Last 1
  if ($launcher) { $settings["java.jdt.ls.java.home"] = $launcher.Path }
  return $settings
}

# Installs the extensions in $Ids that `<Cli> --list-extensions` does not
# show, through the editor's own CLI (`code` / `rscode`), into its default
# profile. $CliArgs is prepended to every call (tests: --user-data-dir /
# --extensions-dir). One failed install is a WARN, the rest still run.
function Install-EditorExtensions {
  param(
    [Parameter(Mandatory)][string]$Cli,
    [Parameter(Mandatory)][string[]]$Ids,
    [string[]]$CliArgs = @(),
    [Parameter(Mandatory)][string]$Tag
  )
  $installed = @(& $Cli @CliArgs --list-extensions 2>$null | ForEach-Object { $_.Trim().ToLowerInvariant() })
  foreach ($id in $Ids) {
    if ($installed -contains $id.ToLowerInvariant()) {
      Write-Log -Tag $Tag -Message "OK extension $id installed"
      continue
    }
    try {
      Invoke-ExternalCommand -Exe $Cli -Arguments (@($CliArgs) + @("--install-extension", $id)) -Label "$Cli --install-extension $id"
    } catch {
      Write-Log -Tag $Tag -Level "WARN" -Message "Installing extension $id failed: $($_.Exception.Message)"
    }
  }
}

# Runs an external program (mise, git, apt-get, ...) and prints clear
# boundary markers around it, so it's unambiguous in the console where this
# repo's own log lines end and the program's OWN output begins - and
# exactly when that program started and finished. The program's
# stdout/stderr are left completely untouched (not captured, not piped,
# not prefixed) so its own live progress bars/spinners still render
# correctly; only the >>>/<<< lines around it come from us.
function Invoke-ExternalCommand {
  param(
    [Parameter(Mandatory)][string]$Exe,
    [string[]]$Arguments = @(),
    [string]$Label = $Exe   # short human name shown in the banners, e.g. "git clone LazyVim/starter"
  )

  $argString = ($Arguments -join " ")
  Write-Log -Tag "external" -Message "STARTING $Label"
  Write-Log -Tag "external" -Message "command: $Exe $argString"
  Write-Log -Tag "external" -Message "--- everything below, until the matching FINISHED line, is printed by $Exe itself, not by this repo's scripts ---"

  $sw = [System.Diagnostics.Stopwatch]::StartNew()
  & $Exe @Arguments
  $exitCode = $LASTEXITCODE
  $sw.Stop()

  Write-Log -Tag "external" -Message "--- end of $Exe output ---"
  Write-Log -Tag "external" -Message "FINISHED $Label (exit code $exitCode, elapsed $([math]::Round($sw.Elapsed.TotalSeconds, 3))s)"

  if ($exitCode -ne 0) {
    throw "$Label exited with code $exitCode"
  }
}

# Sets a user-scope environment variable, persisted and in the current
# session.
#   Windows: HKCU\Environment (registry).
#   Linux:   ~/.profile (idempotent export line).
function Set-UserEnvVar {
  param(
    [Parameter(Mandatory)][string]$Name,
    [Parameter(Mandatory)][string]$Value
  )
  Write-Log -Message "Set-UserEnvVar: $Name=$Value"

  if ($IsWindows) {
    [Environment]::SetEnvironmentVariable($Name, $Value, "User")
  }
  if ($IsLinux) {
    $rc = "$HOME/.profile"
    if (-not (Test-Path $rc)) { New-Item -ItemType File -Path $rc -Force | Out-Null }
    $marker = "export $Name="
    if (Select-String -Path $rc -Pattern ([regex]::Escape($marker)) -Quiet -ErrorAction SilentlyContinue) {
      # Replace the existing line so re-runs update the value instead of
      # accumulating duplicate exports.
      (Get-Content $rc) | ForEach-Object {
        if ($_ -match "^export $([regex]::Escape($Name))=") { "export $Name=`"$Value`"" } else { $_ }
      } | Set-Content $rc
      Write-Log -Message "-> updated existing export in $rc"
    } else {
      Add-Content -Path $rc -Value "`nexport $Name=`"$Value`""
      Write-Log -Message "-> appended new export to $rc"
    }
  }
  Set-Item -Path "Env:$Name" -Value $Value
}

# --- Tool catalog (catalog.psd1) ---------------------------------------------
# Reads catalog.psd1, validates every entry and returns them in file order as
# objects with every field filled in (defaults documented in catalog.psd1).
# Throws one error listing every problem found, so a broken catalog fails
# before anything is installed. -RepoRoot is where Sync sources and scripts
# are checked (default: the repo this file belongs to).
function Import-ToolCatalog {
  param([string]$Path, [string]$RepoRoot)
  if (-not $RepoRoot) { $RepoRoot = Split-Path -Parent $PSScriptRoot }
  if (-not $Path) { $Path = Join-Path $RepoRoot "catalog.psd1" }
  $data = Import-PowerShellDataFile -LiteralPath $Path
  $known = @("Name", "Description", "Needs", "Platform", "Hard", "Command", "Pin", "Mise", "Env", "Sync", "Note", "Replaces", "Folder", "Script", "Arguments", "MiseTools")
  $pinsPath = Join-Path $RepoRoot "pins.psd1"
  $pinNames = if (Test-Path -LiteralPath $pinsPath) { @((Import-PowerShellDataFile -LiteralPath $pinsPath).Keys) } else { @() }
  $declarativeOnly = @("Env", "Sync", "Note", "Replaces")
  $scriptedOnly = @("Folder", "Script", "Arguments", "MiseTools")
  $problems = [System.Collections.Generic.List[string]]::new()
  $entries = [System.Collections.Generic.List[object]]::new()
  $seen = @{}
  # Every non-hard entry has a <NAME>__INSTALL key in defaults.properties
  # (checked when that file exists; fixture repos may have none).
  $defaultsPath = Join-Path $RepoRoot "defaults.properties"
  $defaultKeys = if (Test-Path -LiteralPath $defaultsPath) { @((Read-PropertiesFile -Path $defaultsPath).Keys) } else { $null }
  $index = 0
  foreach ($raw in @($data.Tools)) {
    $index++
    $label = if ($raw.Name) { "'$($raw.Name)'" } else { "#$index" }
    foreach ($key in $raw.Keys) { if ($known -notcontains $key) { $problems.Add("$label has unknown field '$key'") } }
    if (-not $raw.Name) { $problems.Add("entry #$index has no Name"); continue }
    if ($seen.ContainsKey($raw.Name)) { $problems.Add("$label is listed twice") }
    if (-not $raw.Description) { $problems.Add("$label has no Description") }
    $platform = if ($raw.Platform) { [string]$raw.Platform } else { "all" }
    if (@("all", "windows", "linux") -notcontains $platform) { $problems.Add("$label has Platform '$platform' (expected all, windows or linux)") }
    foreach ($dep in @($raw.Needs)) {
      if ($dep -and -not $seen.ContainsKey($dep)) { $problems.Add("$label needs '$dep', which is not an EARLIER entry") }
    }
    if ($raw.Pin -and $pinNames -notcontains $raw.Pin) { $problems.Add("$label has Pin '$($raw.Pin)', which pins.psd1 does not have") }
    if ($raw.Pin -and $raw.ContainsKey("Command") -and -not $raw.Command) { $problems.Add("$label has a Pin but no Command to read the version from") }
    $installKey = if ($raw.Hard) { "" } else { Get-InstallKey -Name $raw.Name }
    if ($null -ne $defaultKeys) {
      if ($installKey -and $defaultKeys -notcontains $installKey) { $problems.Add("$label has no $installKey in defaults.properties (true or false)") }
      if (-not $installKey -and $defaultKeys -contains (Get-InstallKey -Name $raw.Name)) { $problems.Add("$label is Hard (always installed) but defaults.properties has $(Get-InstallKey -Name $raw.Name)") }
    }
    $mise = @($raw.Mise | Where-Object { $_ })
    $declarative = $mise.Count -gt 0
    if ($declarative) {
      foreach ($key in $scriptedOnly) { if ($raw.ContainsKey($key)) { $problems.Add("$label has Mise and $key (a declarative entry has no script)") } }
      foreach ($spec in $mise) { if ("$spec" -notmatch '^[A-Za-z0-9][A-Za-z0-9._/@:+-]*$') { $problems.Add("$label has an invalid Mise spec '$spec'") } }
      foreach ($old in @($raw.Replaces | Where-Object { $_ })) {
        if ("$old" -notmatch '^[A-Za-z0-9][A-Za-z0-9._/:+-]*$') { $problems.Add("$label replaces an invalid mise key '$old'") }
        if ($mise -contains $old) { $problems.Add("$label replaces '$old', which is one of its own Mise specs") }
      }
      if ($raw.Env -and $raw.Env -isnot [hashtable]) { $problems.Add("$label has an Env that is not a hashtable") }
      foreach ($sync in @($raw.Sync | Where-Object { $_ })) {
        if ($sync -isnot [hashtable] -or -not $sync.Source -or -not $sync.Target) { $problems.Add("$label has a Sync entry without Source and Target"); continue }
        $source = Join-Path $RepoRoot ($sync.Source -replace '[\\/]', [System.IO.Path]::DirectorySeparatorChar)
        if (-not (Test-Path -LiteralPath $source)) { $problems.Add("$label syncs '$($sync.Source)', which does not exist") }
        if ($sync.Target -notmatch '^~[\\/]') { $problems.Add("$label syncs to '$($sync.Target)' (Target must start with ~/)") }
      }
    } else {
      foreach ($key in $declarativeOnly) { if ($raw.ContainsKey($key)) { $problems.Add("$label has $key but no Mise ($key is for declarative entries)") } }
      $folder = if ($raw.Folder) { [string]$raw.Folder } else { [string]$raw.Name }
      $script = if ($raw.Script) { [string]$raw.Script } else { "install.ps1" }
      if (-not (Test-Path -LiteralPath (Join-Path $RepoRoot $folder $script) -PathType Leaf)) { $problems.Add("$label has neither Mise nor a script at $folder/$script") }
    }
    $seen[$raw.Name] = $true
    $entries.Add([pscustomobject]@{
        Name        = [string]$raw.Name
        Description = [string]$raw.Description
        Needs       = @($raw.Needs | Where-Object { $_ })
        Platform    = $platform
        Hard        = [bool]$raw.Hard
        InstallKey  = $installKey
        Command     = if ($raw.ContainsKey("Command")) { [string]$raw.Command } else { [string]$raw.Name }
        Pin         = [string]$raw.Pin
        Declarative = $declarative
        Mise        = $mise
        Env         = if ($raw.Env -is [hashtable]) { $raw.Env } else { @{} }
        Sync        = @($raw.Sync | Where-Object { $_ })
        Replaces    = @($raw.Replaces | Where-Object { $_ })
        Note        = [string]$raw.Note
        Folder      = if ($raw.Folder) { [string]$raw.Folder } else { [string]$raw.Name }
        Script      = if ($raw.Script) { [string]$raw.Script } else { "install.ps1" }
        Arguments   = if ($raw.Arguments -is [hashtable]) { $raw.Arguments } else { @{} }
        # @(...) around the if: a statement's output is unrolled, which would
        # turn a one-element array into a bare string ([0] = its first char).
        MiseTools   = @(if ($declarative) { $mise | ForEach-Object { ($_ -replace '\[.*$', '') -replace '@[^/]*$', '' } } else { $raw.MiseTools | Where-Object { $_ } })
      })
  }
  if ($problems.Count -gt 0) { throw "Invalid tool catalog ${Path}:`n  - $($problems -join "`n  - ")" }
  return $entries.ToArray()
}

# True when a catalog entry applies to the running OS.
function Test-CatalogPlatform {
  param([Parameter(Mandatory)]$Entry)
  switch ($Entry.Platform) {
    "windows" { return [bool]$IsWindows }
    "linux"   { return [bool]$IsLinux }
    default   { return $true }
  }
}

# Installs a DECLARATIVE catalog entry: `mise use --global <spec>@<pin>` for
# each Mise spec (pin = its <TOOL>__VERSION key, see Get-VersionPinKey; empty =
# latest), then its Env vars (Set-UserEnvVar), then its Sync files
# (Sync-DotLink), then its Note. Idempotent like each of those steps. A
# platform-specific entry no-ops (with a log line) on the other OS.
function Install-CatalogTool {
  param([Parameter(Mandatory)]$Entry, [string]$RepoRoot)
  if (-not $RepoRoot) { $RepoRoot = Split-Path -Parent $PSScriptRoot }
  if (-not $Entry.Declarative) { throw "Install-CatalogTool: '$($Entry.Name)' is a scripted entry (run $($Entry.Folder)/$($Entry.Script) instead)" }
  if (-not (Test-CatalogPlatform -Entry $Entry)) {
    Write-Log -Tag $Entry.Name -Message "Skipped: $($Entry.Name) is $($Entry.Platform)-only"
    return
  }
  $config = Get-AppConfig
  for ($i = 0; $i -lt $Entry.Mise.Count; $i++) {
    $key = Get-VersionPinKey -Name $Entry.Name -Spec $Entry.Mise[$i] -Index $i
    $spec = Get-PinnedMiseSpec -Spec $Entry.Mise[$i] -Key $key -Config $config
    # Replaces applies once, with the first spec (the keys are removed then).
    Invoke-MiseUse -Spec $spec -Replaces ($i -eq 0 ? $Entry.Replaces : @()) -Tag $Entry.Name
  }
  foreach ($name in ($Entry.Env.Keys | Sort-Object)) {
    Set-UserEnvVar -Name $name -Value ([string]$Entry.Env[$name])
  }
  if ($Entry.Sync.Count -gt 0) {
    $paths = Get-BootstrapPaths
    foreach ($sync in $Entry.Sync) {
      $source = Join-Path $RepoRoot ($sync.Source -replace '[\\/]', [System.IO.Path]::DirectorySeparatorChar)
      Sync-DotLink -Source $source -Target $sync.Target -BackupDir $paths.BackupDir
    }
  }
  if ($Entry.Note) { Write-Log -Tag $Entry.Name -Message $Entry.Note }
}

# What Invoke-MiseUse removes for -Replaces, as a pure function
# (fixture-tested): Unuse = the replaced keys present in mise's global config
# (-GlobalTools, Get-MiseGlobalTools); Uninstall = "<key>@<version>" for every
# installed version filed under EXACTLY that key in -Installed
# (Get-MiseInstalledTools: `mise ls --installed --json`, which lists a short
# name's install dir apart from its backend spec's). Never the new spec.
function Get-MiseReplacePlan {
  param([string[]]$Replaces = @(), [hashtable]$GlobalTools = @{}, [hashtable]$Installed = @{}, [string]$Spec = "")
  $new = ($Spec -replace '\[.*$', '') -replace '@[^/]*$', ''
  $unuse = @(); $uninstall = @()
  foreach ($key in @($Replaces | Where-Object { $_ -and $_ -ne $new })) {
    if ($GlobalTools.ContainsKey($key)) { $unuse += $key }
    foreach ($item in @($Installed[$key] | Where-Object { $_ -and $_.version })) { $uninstall += "$key@$($item.version)" }
  }
  return [pscustomobject]@{ Unuse = $unuse; Uninstall = $uninstall }
}

# `mise use --global <Spec>`, moving the tool off the mise keys in -Replaces
# (the registry short name it was installed under before it got a
# backend-qualified spec). Order is load-bearing, checked on mise 2026.12.9:
#   1. `mise unuse --global --no-prune <old>` BEFORE the use: mise treats a
#      short name and its backend spec as one tool there, so running it
#      after the use would drop the new entry too (and prune nothing);
#   2. `mise use --global <Spec>`;
#   3. `mise uninstall <old>@<version>` removes only the old install dir
#      (installs/<old>), never the new one. A failure there is a WARN.
# A failed use throws with the old entry already gone from the config; the
# old install is still on disk, and re-running the stage finishes the move.
function Invoke-MiseUse {
  param([Parameter(Mandatory)][string]$Spec, [string[]]$Replaces = @(), [string]$Tag = "common", [string]$Label)
  if (-not $Label) { $Label = "mise use --global $Spec" }
  $plan = $null
  if (@($Replaces | Where-Object { $_ }).Count -gt 0) {
    $plan = Get-MiseReplacePlan -Replaces $Replaces -GlobalTools (Get-MiseGlobalTools) -Installed (Get-MiseInstalledTools) -Spec $Spec
    foreach ($key in $plan.Unuse) {
      Write-Log -Tag $Tag -Message "Replacing mise key '$key' with '$Spec'"
      Invoke-ExternalCommand -Exe "mise" -Arguments @("unuse", "--global", "--no-prune", $key) -Label "mise unuse --global --no-prune $key"
    }
  }
  Invoke-ExternalCommand -Exe "mise" -Arguments @("use", "--global", $Spec) -Label $Label
  foreach ($item in @($plan.Uninstall)) {
    if (-not $item) { continue }
    try {
      Invoke-ExternalCommand -Exe "mise" -Arguments @("uninstall", $item) -Label "mise uninstall $item"
    } catch {
      Write-Log -Tag $Tag -Level "WARN" -Message "Could not uninstall ${item}: $($_.Exception.Message). Run 'mise uninstall $item' by hand."
    }
  }
}

# Every installed mise tool: `mise ls --installed --json` as a hashtable,
# key -> array of { version, install_path, ... }. Empty when mise fails.
function Get-MiseInstalledTools {
  $mise = Get-Command mise -ErrorAction SilentlyContinue
  if (-not $mise) { return @{} }
  try {
    $result = Invoke-ProcessWithTimeout -FilePath $mise.Source -Arguments @("ls", "--installed", "--json") -TimeoutSec 60
    if ($result.ExitCode -ne 0 -or -not $result.StdOut.Trim()) { return @{} }
    return ($result.StdOut | ConvertFrom-Json -AsHashtable)
  } catch {
    Write-Log -Tag "bootstrap" -Level "WARN" -Message "Could not read mise's installed tools: $($_.Exception.Message)"
    return @{}
  }
}

# mise's global tools: `mise ls --global --json` as a hashtable, tool key ->
# array of { version, requested_version, installed, ... }. Empty when mise is
# missing or fails (the status then falls back to the command check).
function Get-MiseGlobalTools {
  $mise = Get-Command mise -ErrorAction SilentlyContinue
  if (-not $mise) { return @{} }
  try {
    $result = Invoke-ProcessWithTimeout -FilePath $mise.Source -Arguments @("ls", "--global", "--json") -TimeoutSec 60
    if ($result.ExitCode -ne 0 -or -not $result.StdOut.Trim()) { return @{} }
    return ($result.StdOut | ConvertFrom-Json -AsHashtable)
  } catch {
    Write-Log -Tag "bootstrap" -Level "WARN" -Message "Could not read mise's global tools: $($_.Exception.Message)"
    return @{}
  }
}

# Installed status of one catalog entry. Pure: mise's data and the command
# lookup are passed in (fixture-tested). Returns Status (OK | MISSING | SKIP
# | DRIFT | N/A), Version (mise's installed versions, comma-separated) and
# Detail.
#   SKIP    the entry is for the other OS;
#   MISSING a mise tool it owns is not in mise's global config or not
#           installed, or its Command is not on PATH;
#   DRIFT   installed, but not the version pinned in -Pins (mise key ->
#           version, from the <TOOL>__VERSION keys), or - for an entry with a
#           Pin (pins.psd1: git, mise) - its Command reports another
#           version than -PinnedVersion: the next install fixes it (git:
#           only this repo's PortableGit, see git/install.ps1);
#   N/A     nothing to check (no Command and no mise tools: fonts, settings);
#   OK      otherwise. Detail notes a Command found outside mise (another
#           copy that shadows or replaces mise's).
# -ResolveCommand gets a command name and returns its path, or $null.
# -CommandVersion gets that path and returns its version (ConvertTo-PinVersion
# of its `--version`), or $null; only called for an entry with a Pin.
function Get-ToolStatus {
  param([Parameter(Mandatory)]$Entry, [hashtable]$MiseTools = @{}, [Parameter(Mandatory)][scriptblock]$ResolveCommand, [hashtable]$Pins = @{}, [string]$PinnedVersion, [string]$PinKey, [scriptblock]$CommandVersion, [bool]$IsWindowsHost = $IsWindows, [bool]$IsLinuxHost = $IsLinux)
  $status = { param($s, $v, $d) [pscustomobject]@{ Name = $Entry.Name; Status = $s; Version = $v; Detail = $d } }
  if (($Entry.Platform -eq "windows" -and -not $IsWindowsHost) -or ($Entry.Platform -eq "linux" -and -not $IsLinuxHost)) {
    return (& $status "SKIP" "" "$($Entry.Platform) only")
  }
  $versions = @(); $problems = @(); $drift = @()
  foreach ($key in @($Entry.MiseTools)) {
    $items = @($MiseTools[$key])
    if (-not $MiseTools.ContainsKey($key) -or $items.Count -eq 0) { $problems += "$key not in mise's global config"; continue }
    $installed = @($items | Where-Object { $_.installed })
    if ($installed.Count -eq 0) { $problems += "$key $($items[0].requested_version) not installed"; continue }
    $have = @($installed | ForEach-Object { [string]$_.version })
    $versions += $have
    $pin = [string]$Pins[$key]
    if ($pin -and $have -notcontains $pin) { $drift += "$key pinned $pin, installed $($have -join ', ')" }
  }
  $detail = ""
  if ($Entry.Command) {
    $path = & $ResolveCommand $Entry.Command
    if (-not $path) { $problems += "$($Entry.Command) not on PATH" }
    elseif (@($Entry.MiseTools).Count -gt 0 -and "$path" -notmatch '[\\/]mise[\\/]') { $detail = "$($Entry.Command) resolves to $path, not mise's" }
    if ($path -and $Entry.Pin -and $PinnedVersion -and $CommandVersion) {
      $have = & $CommandVersion $path
      if ($have) { $versions += $have }
      $pinLabel = $PinKey ? "$PinKey=$PinnedVersion" : $PinnedVersion
      if ($have -ne $PinnedVersion) { $drift += "$($Entry.Command) at $path is $(if ($have) { $have } else { 'of unknown version' }), pinned $pinLabel" }
    }
  } elseif (@($Entry.MiseTools).Count -eq 0) {
    return (& $status "N/A" "" "nothing to check")
  }
  $version = ($versions | Select-Object -Unique) -join ", "
  if ($problems.Count -gt 0) { return (& $status "MISSING" $version ($problems -join "; ")) }
  if ($drift.Count -gt 0) { return (& $status "DRIFT" $version ($drift -join "; ")) }
  return (& $status "OK" $version $detail)
}

# Before a reinstall: `mise install --force <key>@<version>` for every
# installed version of every mise tool the entry owns, so the stage that
# runs next starts from freshly downloaded files. Tools not installed yet
# are left to the stage itself.
function Invoke-MiseReinstall {
  param([Parameter(Mandatory)]$Entry, [hashtable]$MiseTools = @{})
  foreach ($key in @($Entry.MiseTools)) {
    foreach ($item in @($MiseTools[$key] | Where-Object { $_ -and $_.installed })) {
      $spec = "$key@$($item.version)"
      Invoke-ExternalCommand -Exe "mise" -Arguments @("install", "--force", $spec) -Label "mise install --force $spec"
    }
  }
}

# --- Install switches (<TOOL>__INSTALL in defaults.properties / application.properties)
# The install switch of a catalog entry: <NAME>__INSTALL (upper case,
# non-alphanumerics -> "_"). Hard entries (mise, git) have none: always on.
function Get-InstallKey {
  param([Parameter(Mandatory)][string]$Name)
  return ($Name.ToUpperInvariant() -replace '[^A-Z0-9]', '_') + "__INSTALL"
}

# $true for an install switch key (<TOOL>__INSTALL; WINDOWS__INSTALL_DIR is
# not one). Duplicated in prereq.ps1 / prereq.sh.
function Test-InstallKey {
  param([AllowEmptyString()][string]$Key)
  return ($Key -cmatch '^[A-Z0-9_]+__INSTALL$')
}

# $true when -All / the dashboard's I include this entry: a Hard entry, or
# its <NAME>__INSTALL is not "false" (case-insensitive). A missing key counts
# as true (Import-ToolCatalog makes defaults.properties list every one;
# Test-AppConfigComplete rejects values other than true/false).
function Test-ToolEnabled {
  param([Parameter(Mandatory)]$Entry, [hashtable]$Config)
  if ($Entry.Hard -or -not $Entry.InstallKey) { return $true }
  if (-not $Config) { $Config = Get-AppConfig }
  return (([string]$Config[$Entry.InstallKey]).Trim() -ine "false")
}
# --- Version pins (<TOOL>__VERSION in defaults.properties / application.properties)
# The pin key of a catalog entry's mise spec: <NAME>__VERSION for the first
# spec, <NAME>__<LAST SEGMENT>_VERSION for the others (kubectl's second spec
# aqua:Azure/kubelogin -> KUBECTL__KUBELOGIN_VERSION). Non-alphanumerics
# become "_".
function Get-VersionPinKey {
  param([Parameter(Mandatory)][string]$Name, [string]$Spec = "", [int]$Index = 0)
  $base = ($Name.ToUpperInvariant() -replace '[^A-Z0-9]', '_') + "__"
  if ($Index -eq 0) { return "${base}VERSION" }
  $segment = (($Spec -replace '\[.*$', '') -split '[:/]')[-1]
  return $base + ($segment.ToUpperInvariant() -replace '[^A-Z0-9]', '_') + "_VERSION"
}

# $true for a generic version pin key: <TOOL>__VERSION or
# <TOOL>__<PART>_VERSION. RUST__VERSION and NODE__VERSION are named like one
# but read with their own rules (Rust: an exact x.y.z turned into a toolchain
# name, so a generic compare would report a false DRIFT; both: empty = newest
# stable / LTS pinned as that exact version, not "latest"), so they are not
# generic pins. Duplicated in prereq.ps1 / prereq.sh.
function Test-VersionPinKey {
  param([AllowEmptyString()][string]$Key)
  return ($Key -cmatch '^[A-Z0-9_]+__([A-Z0-9_]*_)?VERSION$') -and (@("RUST__VERSION", "NODE__VERSION") -notcontains $Key)
}

# $null when a <TOOL>__VERSION value is empty (= latest) or looks like a version
# (1.2.3, 26.5.6, 3.8a, 1.151.0.4, latest); else the error text.
function Get-VersionPinError {
  param([AllowEmptyString()][string]$Value)
  $v = ([string]$Value).Trim()
  if (-not $v) { return $null }
  if ($v -notmatch '^[0-9A-Za-z][0-9A-Za-z._+-]*$') { return "'$v' must be a version like 1.2.3 (or empty = latest)" }
  return $null
}

# "<spec>@<pin>" when $Key has a value in $Config, else the bare spec
# (mise then takes the latest). mise reads "github:o/r[options]@1.2.3", so
# the pin goes after any [options] block.
function Get-PinnedMiseSpec {
  param([Parameter(Mandatory)][string]$Spec, [Parameter(Mandatory)][string]$Key, [hashtable]$Config)
  if (-not $Config) { $Config = Get-AppConfig }
  $pin = ([string]$Config[$Key]).Trim()
  $err = Get-VersionPinError -Value $pin
  if ($err) { throw "${Key}: $err" }
  if (-not $pin) { return $Spec }
  return "$Spec@$pin"
}

# mise key -> pinned version for one catalog entry (only pins with a value).
# Declarative: each Mise spec's <TOOL>__VERSION key. Scripted: <NAME>__VERSION for
# its first MiseTools key (rust/node/java use their own keys, not these).
function Get-EntryPins {
  param([Parameter(Mandatory)]$Entry, [hashtable]$Config)
  $pins = @{}
  if ($Entry.Declarative) {
    for ($i = 0; $i -lt $Entry.Mise.Count; $i++) {
      $key = Get-VersionPinKey -Name $Entry.Name -Spec $Entry.Mise[$i] -Index $i
      if (-not (Test-VersionPinKey -Key $key)) { continue }
      $v = ([string]$Config[$key]).Trim()
      if ($v) { $pins[$Entry.MiseTools[$i]] = $v }
    }
  } elseif (@($Entry.MiseTools).Count -gt 0) {
    $key = Get-VersionPinKey -Name $Entry.Name
    if (-not (Test-VersionPinKey -Key $key)) { return $pins }
    $v = ([string]$Config[$key]).Trim()
    if ($v) { $pins[$Entry.MiseTools[0]] = $v }
  }
  return $pins
}

# Every pinned spec of the catalog with its pin key, for -Outdated: a list of
# { Tool; Key; Spec (no [options], no version); Pin }.
function Get-CatalogPins {
  param([Parameter(Mandatory)][object[]]$Catalog, [hashtable]$Config)
  $out = @()
  foreach ($entry in $Catalog) {
    $specs = $entry.Declarative ? @($entry.Mise) : @($entry.MiseTools | Select-Object -First 1)
    for ($i = 0; $i -lt $specs.Count; $i++) {
      $key = Get-VersionPinKey -Name $entry.Name -Spec $specs[$i] -Index $i
      if (-not (Test-VersionPinKey -Key $key) -or -not $Config.ContainsKey($key)) { continue }
      $out += [pscustomobject]@{ Tool = $entry.Name; Key = $key; Spec = ($specs[$i] -replace '\[.*$', ''); Pin = ([string]$Config[$key]).Trim() }
    }
  }
  return $out
}
