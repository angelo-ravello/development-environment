#Requires -Version 7.0
<#
  Unified installer entry point - runs under pwsh7 on BOTH Windows and Linux.

  Do not run this directly on a brand new machine: use prereq.ps1 (Windows)
  or prereq.sh (Linux) first. Those install pwsh7 if it isn't already
  present (nothing else is guaranteed to exist on a fresh machine). They do
  NOT hand off to this script: open a NEW terminal afterwards (so the
  updated PATH is picked up) and run it yourself:

    pwsh ./main.ps1                     dashboard: configuration + every tool's
                                        status, then I/R/V/numbers/Q
    pwsh ./main.ps1 -All                everything, non-interactive
    pwsh ./main.ps1 -Tool lazysql       one or more tools ("a,b" or -Tool a,b)
    pwsh ./main.ps1 -All -Reinstall     same, forcing mise to re-download
    pwsh ./main.ps1 -Verify             status of every tool; exit code 1
                                        when one is MISSING (-Tool narrows it)
    pwsh ./main.ps1 -Outdated           pins (<TOOL>__VERSION) with a newer release
    pwsh ./main.ps1 -List               print the tools and exit

  Every tool but mise and git has a <TOOL>__INSTALL switch (defaults.properties,
  overridable in application.properties). Tools set to false (by default
  rscode and toolbox) are NOT part of -All, of the dashboard's "I" nor of -Verify: the
  dashboard lists them in a separate "Other installs" section (pick them by
  number), and -Tool installs them when named (with a WARN).

  There is no external orchestration tool involved (no rotz, no dot.yaml
  manifests) - this script IS the orchestrator. catalog.psd1 is the single
  source of truth: one ordered table with every tool's name, description,
  platform and hard dependencies. A simple tool is DECLARATIVE there (mise
  specs, env vars, config files), installed by Install-CatalogTool
  (lib/common.ps1); any other tool runs its own <folder>/install.ps1.
  Canonical order (also the order selections run in):

    1. Environment variables ($DOTFILES, and on Windows only, XDG_*) -
       always runs first, whatever was selected.
    2. mise       - "hard" tool: every mise-installed tool needs it, and
                    everything downstream would just fail confusingly
                    without it, so a failure aborts the whole run instead
                    of continuing.
    3. git        - also hard: neovim's install step needs `git` on PATH to
                    clone LazyVim (tmux clones its plugins with it too).
    4. fonts, windows-terminal, atac, gh, python, rust, zig, java,
       maven, fzf, zoxide, yazi, tmux, lazygit, lazysql, tree-sitter,
       node, ripgrep, fd, rumdl, jq, bat, eza, sd, d2, neovim - "soft" stages: a
       failure is logged and the run keeps going, since none of these block
       each other. windows-terminal no-ops on Linux (nothing to configure)
       and tmux no-ops on Windows (no native build); neovim is last
       because it depends on mise, git, tree-sitter, node, ripgrep, fd and
       rumdl.

  Selections (-Tool / menu) run the selected tools in canonical order. For
  every hard dependency (mise, git) the selection needs that is NOT already
  resolvable on PATH, its stage is added first and runs as a hard stage.
  Explicitly selecting mise or git always runs them (hard).

  Every stage is run through Invoke-Stage (lib/common.ps1), which logs a
  start line, an end line with elapsed time, and - on failure - an ERROR
  line, all in the same "[yyyy-MM-dd HH:mm:ss.fff] [LEVEL] [tag] message"
  format every script in this repo uses. That timestamp (millisecond
  resolution) is what lets you look at the console output after a hang and
  see exactly which stage was running and how long it had already been
  running for.

  Config files are deployed per tool with Sync-DotLink (a declarative
  entry's Sync field, or the tool's own install.ps1) - there's no separate
  "link" pass here.
#>
[CmdletBinding()]
param(
  [switch]$All,
  [string[]]$Tool,
  [switch]$List,
  [switch]$Verify,
  [switch]$Reinstall,
  [switch]$Outdated
)

$ErrorActionPreference = "Stop"

if ($PSVersionTable.PSVersion.Major -lt 7) {
  throw "main.ps1 requires pwsh7, but is running under PowerShell $($PSVersionTable.PSVersion). Run prereq.ps1 (Windows) or prereq.sh (Linux) first - they install pwsh7 - then open a new terminal and run 'pwsh ./main.ps1'."
}

. (Join-Path $PSScriptRoot "lib" "common.ps1")

# --- Tool catalog: catalog.psd1, the ONE ordered table everything below
# derives from (fields and defaults documented at its top). Import-ToolCatalog
# validates it and throws before anything runs when an entry is broken.
$Catalog = Import-ToolCatalog -Path (Join-Path $PSScriptRoot "catalog.psd1") -RepoRoot $PSScriptRoot
# What -All, the dashboard's "I" and -Verify cover: the tools whose
# <TOOL>__INSTALL is true (mise and git always). The rest is $OffCatalog.
$AppConfig = Get-AppConfig
$MenuCatalog = @($Catalog | Where-Object { Test-ToolEnabled -Entry $_ -Config $AppConfig })
$OffCatalog = @($Catalog | Where-Object { -not (Test-ToolEnabled -Entry $_ -Config $AppConfig) })

function Get-PlatformLabel {
  param([Parameter(Mandatory)][string]$Platform)
  switch ($Platform) {
    "windows" { return " [Windows only]" }
    "linux"   { return " [Linux only]" }
    default   { return "" }
  }
}

# Turns the raw -Tool value into canonical tool names. `pwsh -File` hands
# "a,b" over as ONE string, so every element is split on commas/whitespace
# too. Unknown names throw, listing the valid ones.
function Resolve-ToolNames {
  param([string[]]$Requested, [Parameter(Mandatory)][object[]]$Catalog)
  $names = @()
  foreach ($item in $Requested) {
    foreach ($token in ($item -split '[,\s]+')) {
      if ($token) { $names += $token }
    }
  }
  $resolved = @()
  $unknown = @()
  foreach ($name in $names) {
    $match = $Catalog | Where-Object { $_.Name -ieq $name } | Select-Object -First 1
    if ($match) { $resolved += $match.Name } else { $unknown += $name }
  }
  if ($unknown.Count -gt 0) {
    throw "Unknown tool(s): $($unknown -join ', '). Valid names: $(($Catalog.Name) -join ', ')"
  }
  return @($resolved | Select-Object -Unique)
}

# Computes what to run, in canonical order: the selected tools plus every
# dependency they need that $TestResolvable says is not available yet
# ($TestResolvable gets the dependency's Command, e.g. rg for ripgrep).
# Returns objects with Tool (catalog entry) and Reason (selected|dependency).
# A missing dependency listed in -Disabled (<TOOL>__INSTALL=false) is never
# added behind the user's back: the plan throws, naming every such conflict.
function Get-InstallPlan {
  param(
    [Parameter(Mandatory)][string[]]$Selected,
    [Parameter(Mandatory)][object[]]$Catalog,
    [Parameter(Mandatory)][scriptblock]$TestResolvable,  # called with a command name, returns $true if already on PATH
    [string[]]$Disabled = @()                            # tool names whose <TOOL>__INSTALL is false
  )
  $wanted = @{}
  $conflicts = @()
  foreach ($name in $Selected) { $wanted[$name] = "selected" }
  foreach ($entry in ($Catalog | Where-Object { $wanted.ContainsKey($_.Name) })) {
    foreach ($dep in $entry.Needs) {
      $depEntry = $Catalog | Where-Object { $_.Name -eq $dep } | Select-Object -First 1
      $depCommand = $depEntry ? $depEntry.Command : $dep
      if ($wanted.ContainsKey($dep) -or (& $TestResolvable $depCommand)) { continue }
      if ($Disabled -contains $dep) {
        $conflicts += "$($entry.Name) needs $dep, but $($depEntry.InstallKey)=false and '$depCommand' is not on PATH"
        continue
      }
      $wanted[$dep] = "dependency"
    }
  }
  if ($conflicts.Count -gt 0) {
    throw "Cannot plan the install: $($conflicts -join '; '). Set that key to true in application.properties, name the tool in -Tool, or leave out the tool that needs it."
  }
  return @($Catalog | Where-Object { $wanted.ContainsKey($_.Name) } |
    ForEach-Object { [pscustomobject]@{ Tool = $_; Reason = $wanted[$_.Name] } })
}

# Parses one line typed at the dashboard prompt. Action is
# all|quit|select|reinstall|verify|invalid. I (install) and A (all, the old
# menu's letter) both mean "all development tools".
function ConvertFrom-MenuInput {
  param([string]$Text, [Parameter(Mandatory)][int]$Count)
  $trimmed = "$Text".Trim()
  if ($trimmed -ieq "a" -or $trimmed -ieq "i") { return [pscustomobject]@{ Action = "all"; Indexes = @(); Error = $null } }
  if ($trimmed -ieq "q") { return [pscustomobject]@{ Action = "quit"; Indexes = @(); Error = $null } }
  if ($trimmed -ieq "r") { return [pscustomobject]@{ Action = "reinstall"; Indexes = @(); Error = $null } }
  if ($trimmed -ieq "v") { return [pscustomobject]@{ Action = "verify"; Indexes = @(); Error = $null } }
  $tokens = @($trimmed -split '[,\s]+' | Where-Object { $_ })
  if ($tokens.Count -eq 0) {
    return [pscustomobject]@{ Action = "invalid"; Indexes = @(); Error = "Nothing entered." }
  }
  $indexes = @()
  foreach ($token in $tokens) {
    $number = 0
    if (-not [int]::TryParse($token, [ref]$number) -or $number -lt 1 -or $number -gt $Count) {
      return [pscustomobject]@{ Action = "invalid"; Indexes = @(); Error = "'$token' is not a number between 1 and $Count (or I / R / V / Q)." }
    }
    $indexes += $number
  }
  return [pscustomobject]@{ Action = "select"; Indexes = @($indexes | Select-Object -Unique); Error = $null }
}

function Write-ToolList {
  param([Parameter(Mandatory)][object[]]$Catalog, [switch]$Numbered, [int]$Start = 1)
  $i = $Start - 1
  foreach ($entry in $Catalog) {
    $i++
    $prefix = $Numbered ? ("{0,2}. " -f $i) : "  "
    Write-Log -Tag "bootstrap" -Message ("{0}{1,-17} {2}{3}" -f $prefix, $entry.Name, $entry.Description, (Get-PlatformLabel $entry.Platform))
  }
}

# Status of every catalog entry (Get-ToolStatus), mise read once.
function Get-CatalogStatus {
  param([Parameter(Mandatory)][object[]]$Catalog)
  $mise = Get-MiseGlobalTools
  $config = Get-AppConfig
  $resolve = { param($name) (Get-Command $name -ErrorAction SilentlyContinue | Select-Object -First 1).Source }
  $commandVersion = { param($path) ConvertTo-PinVersion ((& $path --version 2>$null) -join "`n") }
  $map = [ordered]@{}
  foreach ($entry in $Catalog) {
    # A pins.psd1 pin applies on its Platform only (PortableGit: Windows;
    # Linux git comes from apt, whatever version the distribution ships).
    $pinned = $null; $pinKey = $null
    if ($entry.Pin) {
      $pin = Get-Pin -Name $entry.Pin -Config $config -AllowUnlisted
      if ($pin.Platform -eq "all" -or ($pin.Platform -eq "windows" -and $IsWindows) -or ($pin.Platform -eq "linux" -and $IsLinux)) { $pinned = $pin.Version; $pinKey = $pin.Key }
    }
    $map[$entry.Name] = Get-ToolStatus -Entry $entry -MiseTools $mise -ResolveCommand $resolve -Pins (Get-EntryPins -Entry $entry -Config $config) -PinnedVersion $pinned -PinKey $pinKey -CommandVersion $commandVersion
  }
  return [pscustomobject]@{ Mise = $mise; Status = $map }
}

# The effective configuration this run applies: this OS's keys and the
# shared ones, in defaults.properties order, each marked default/override.
function Write-ConfigSummary {
  param([Parameter(Mandatory)][string]$RepoRoot)
  $layers = Get-AppConfigLayers
  $otherOs = $IsWindows ? "LINUX__" : "WINDOWS__"
  $order = @(Get-Content -LiteralPath (Join-Path $RepoRoot "defaults.properties") |
      ForEach-Object { if ($_ -match '^\s*([A-Za-z0-9_]+)\s*=') { $Matches[1] } })
  $keys = @($order + @($layers.Effective.Keys | Sort-Object) | Select-Object -Unique | Where-Object { -not $_.StartsWith($otherOs) })
  Write-Log -Tag "bootstrap" -Message "Configuration (defaults.properties + overrides from application.properties):"
  foreach ($key in $keys) {
    $source = ($layers.Source[$key] -eq "override") ? "override" : "default"
    Write-Log -Tag "bootstrap" -Message ("  {0,-33} {1,-9} {2}" -f $key, $source, $layers.Effective[$key])
  }
}

# Numbered status table: main tools first, then the optional ones under
# their own heading (numbering runs over both, as the prompt expects).
function Write-StatusTable {
  param([Parameter(Mandatory)][object[]]$Entries, [Parameter(Mandatory)]$Status, [switch]$Numbered, [int]$Start = 1)
  $i = $Start - 1
  foreach ($entry in $Entries) {
    $i++
    $st = $Status[$entry.Name]
    $version = "$($st.Version)"
    if ($version.Length -gt 22) { $version = $version.Substring(0, 20) + ".." }
    $prefix = $Numbered ? ("{0,2}. " -f $i) : "  "
    $level = (@("MISSING", "DRIFT") -contains $st.Status) ? "WARN" : "INFO"
    Write-Log -Tag "bootstrap" -Level $level -Message ("{0}{1,-17} {2,-8} {3,-22} {4}{5}" -f $prefix, $entry.Name, $st.Status, $version, $entry.Description, (Get-PlatformLabel $entry.Platform))
    if ($st.Detail -and $st.Status -ne "N/A" -and $st.Status -ne "SKIP") {
      Write-Log -Tag "bootstrap" -Level $level -Message ("      -> {0}" -f $st.Detail)
    }
  }
}

# Prints the status of the given entries; returns the names that are MISSING
# or DRIFT (installed, but not the pinned version).
function Invoke-Verify {
  param([Parameter(Mandatory)][object[]]$Entries, [Parameter(Mandatory)]$Status)
  Write-Log -Tag "bootstrap" -Message "Verify:"
  Write-StatusTable -Entries $Entries -Status $Status
  $missing = @($Entries | Where-Object { @("MISSING", "DRIFT") -contains $Status[$_.Name].Status } | ForEach-Object { $_.Name })
  if ($missing.Count -gt 0) {
    Write-Log -Tag "bootstrap" -Level "WARN" -Message "Verify: $($missing.Count) tool(s) MISSING or not at their pinned version (DRIFT): $($missing -join ', '). Fix them with: pwsh ./main.ps1 -Tool $($missing -join ',')"
  } else {
    Write-Log -Tag "bootstrap" -Message "Verify: every tool checked is installed."
  }
  return $missing
}

# Interactive dashboard: the configuration this run applies and every
# tool's status, then one action. Returns @{ Action = install|reinstall|
# verify|quit; Names }. Numbers run over the whole catalog: the tools with
# <TOOL>__INSTALL=true first, then "Other installs" (false). I (or A) =
# all the first ones; R asks which tools to reinstall.
function Read-DashboardAction {
  param([Parameter(Mandatory)][object[]]$Catalog, [Parameter(Mandatory)]$Status, [hashtable]$Config)
  $main = @($Catalog | Where-Object { Test-ToolEnabled -Entry $_ -Config $Config })
  $other = @($Catalog | Where-Object { -not (Test-ToolEnabled -Entry $_ -Config $Config) })
  $ordered = @($main) + @($other)
  Write-ConfigSummary -RepoRoot $PSScriptRoot
  Write-Log -Tag "bootstrap" -Message "Development tools (status, installed version):"
  Write-StatusTable -Entries $main -Status $Status -Numbered
  if ($other.Count -gt 0) {
    Write-Log -Tag "bootstrap" -Message "Other installs (<TOOL>__INSTALL=false, not included in I nor V; pick them by number):"
    Write-StatusTable -Entries $other -Status $Status -Numbered -Start ($main.Count + 1)
  }
  Write-Log -Tag "bootstrap" -Message "I = install/update all development tools, numbers = install those (e.g. 3,5 7), R = reinstall, V = verify, Q = quit."
  while ($true) {
    $parsed = ConvertFrom-MenuInput -Text (Read-Host "Action") -Count $ordered.Count
    switch ($parsed.Action) {
      "quit"   { return [pscustomobject]@{ Action = "quit"; Names = @() } }
      "verify" { return [pscustomobject]@{ Action = "verify"; Names = @($main.Name) } }
      "all"    { return [pscustomobject]@{ Action = "install"; Names = @($main.Name) } }
      "select" { return [pscustomobject]@{ Action = "install"; Names = @($parsed.Indexes | ForEach-Object { $ordered[$_ - 1].Name }) } }
      "reinstall" {
        while ($true) {
          $which = ConvertFrom-MenuInput -Text (Read-Host "Reinstall which? (I = all development tools, numbers, Q = back)") -Count $ordered.Count
          if ($which.Action -eq "all") { return [pscustomobject]@{ Action = "reinstall"; Names = @($main.Name) } }
          if ($which.Action -eq "select") { return [pscustomobject]@{ Action = "reinstall"; Names = @($which.Indexes | ForEach-Object { $ordered[$_ - 1].Name }) } }
          if ($which.Action -eq "quit") { break }
          Write-Log -Tag "bootstrap" -Level "WARN" -Message "Invalid selection: $($which.Error ? $which.Error : 'use I, numbers or Q')"
        }
        Write-Log -Tag "bootstrap" -Message "I = install/update all, numbers = install those, R = reinstall, V = verify, Q = quit."
      }
      default  { Write-Log -Tag "bootstrap" -Level "WARN" -Message "Invalid action: $($parsed.Error)" }
    }
  }
}

# Windows-only, read-only: reports whether OS-wide long path support
# (HKLM ...\FileSystem\LongPathsEnabled) is on. Reading HKLM needs no admin;
# this repo never writes it (that needs an elevated shell). Git already
# copes through core.longpaths in git/gitconfig. Returns $true when enabled.
function Test-WindowsLongPaths {
  $regPath = 'HKLM:\SYSTEM\CurrentControlSet\Control\FileSystem'
  $value = (Get-ItemProperty -LiteralPath $regPath -Name LongPathsEnabled -ErrorAction SilentlyContinue).LongPathsEnabled
  if ($value -eq 1) {
    Write-Log -Tag "bootstrap" -Message "Windows long paths: OK (LongPathsEnabled = 1)"
    return $true
  }
  Write-Log -Tag "bootstrap" -Level "WARN" -Message "Windows long paths are NOT enabled (LongPathsEnabled = $(if ($null -eq $value) { 'not set' } else { $value })). Git already handles long paths through core.longpaths, but other tools (Maven/node_modules trees beyond 260 chars) may still fail. Enabling it OS-wide needs admin, so this repo never does it; from an ELEVATED PowerShell run: New-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\FileSystem' -Name LongPathsEnabled -Value 1 -PropertyType DWORD -Force"
  return $false
}

# --- Decide what to install --------------------------------------------------
if ($List) {
  Write-Log -Tag "bootstrap" -Message "Tools (canonical install order):"
  Write-ToolList -Catalog $MenuCatalog
  Write-Log -Tag "bootstrap" -Message "Other installs (<TOOL>__INSTALL=false: not in -All; pick them in the menu or use -Tool <name>):"
  Write-ToolList -Catalog $OffCatalog
  return
}

if ($All -and $Tool) { throw "-All and -Tool are mutually exclusive." }
if ($Outdated -and ($All -or $Tool -or $Verify -or $Reinstall)) { throw "-Outdated only reads: it cannot be combined with -All, -Tool, -Verify or -Reinstall." }
if ($Verify -and ($All -or $Reinstall)) { throw "-Verify only checks: it cannot be combined with -All or -Reinstall (use -Tool to narrow it)." }

# Every required application.properties value (this OS's paths + git identity)
# must be filled in - prereq.ps1/prereq.sh ask for them; this catches a
# hand-edited or skipped file before anything is installed.
Test-AppConfigComplete

if ($Outdated) {
  # Read-only: `mise latest <spec>` for every pinned spec (mise's own
  # release-age filter applies), compared with the pin.
  $config = Get-AppConfig
  $mise = Get-Command mise -ErrorAction SilentlyContinue
  if (-not $mise) { throw "-Outdated needs mise on PATH." }
  $newer = 0
  foreach ($pin in (Get-CatalogPins -Catalog $Catalog -Config $config)) {
    $result = Invoke-ProcessWithTimeout -FilePath $mise.Source -Arguments @("latest", $pin.Spec) -TimeoutSec 60
    $latest = ("$($result.StdOut)".Trim() -split "`r?`n")[-1].Trim()
    if ($result.ExitCode -ne 0 -or -not $latest) {
      Write-Log -Tag "bootstrap" -Level "WARN" -Message ("  {0,-34} {1,-12} could not read the latest version (mise latest {2}, exit code {3})" -f $pin.Key, $pin.Pin, $pin.Spec, $result.ExitCode)
    } elseif (-not $pin.Pin) {
      Write-Log -Tag "bootstrap" -Message ("  {0,-34} {1,-12} empty pin = latest ({2})" -f $pin.Key, "-", $latest)
    } elseif ($latest -ne $pin.Pin) {
      $newer++
      Write-Log -Tag "bootstrap" -Level "WARN" -Message ("  {0,-34} {1,-12} -> {2}" -f $pin.Key, $pin.Pin, $latest)
    } else {
      Write-Log -Tag "bootstrap" -Message ("  {0,-34} {1,-12} up to date" -f $pin.Key, $pin.Pin)
    }
  }
  Write-Log -Tag "bootstrap" -Message "$newer pin(s) have a newer release. To bump one, edit it in defaults.properties (or override it in application.properties), then run: pwsh ./main.ps1 -Tool <name>"
  return
}

if ($Verify) {
  $scope = $MenuCatalog
  if ($Tool) {
    $names = Resolve-ToolNames -Requested $Tool -Catalog $Catalog
    $scope = @($Catalog | Where-Object { $names -contains $_.Name })
  }
  $missing = Invoke-Verify -Entries $scope -Status (Get-CatalogStatus -Catalog $scope).Status
  exit ($missing.Count -gt 0 ? 1 : 0)
}

if ($All) {
  $selected = @($MenuCatalog.Name)
} elseif ($Tool) {
  $selected = Resolve-ToolNames -Requested $Tool -Catalog $Catalog
  if ($selected.Count -eq 0) { throw "-Tool was given but no tool names were found in it. Use -List to see the valid names." }
  foreach ($off in @($OffCatalog | Where-Object { $selected -contains $_.Name })) {
    Write-Log -Tag "bootstrap" -Level "WARN" -Message "$($off.Name): $($off.InstallKey)=false, installing it anyway because -Tool names it."
  }
} else {
  if ($Reinstall) { throw "-Reinstall needs -All or -Tool <name[,name...]> (or pick R in the dashboard)." }
  if (-not [Environment]::UserInteractive -or [Console]::IsInputRedirected) {
    throw "No interactive terminal available for the dashboard. Re-run with -All (everything), -Tool <name[,name...]> (see -List) or -Verify."
  }
  $dashboard = Read-DashboardAction -Catalog $Catalog -Status (Get-CatalogStatus -Catalog $Catalog).Status -Config $AppConfig
  switch ($dashboard.Action) {
    "quit" {
      Write-Log -Tag "bootstrap" -Message "Quit - nothing installed."
      return
    }
    "verify" {
      $scope = @($Catalog | Where-Object { $dashboard.Names -contains $_.Name })
      $missing = Invoke-Verify -Entries $scope -Status (Get-CatalogStatus -Catalog $scope).Status
      exit ($missing.Count -gt 0 ? 1 : 0)
    }
    "reinstall" { $Reinstall = $true }
  }
  $selected = $dashboard.Names
}

# mise's view before anything runs, for -Reinstall's `mise install --force`.
$miseBefore = $Reinstall ? (Get-MiseGlobalTools) : @{}

$RepoRoot = $PSScriptRoot
$HomeDir = Get-HomeDir

Write-Log -Tag "bootstrap" -Message "Dotfiles repo: $RepoRoot"
Write-Log -Tag "bootstrap" -Message "pwsh version: $($PSVersionTable.PSVersion)  IsWindows=$IsWindows  IsLinux=$IsLinux  Home=$HomeDir"

$plan = Get-InstallPlan -Selected $selected -Catalog $Catalog -Disabled @($OffCatalog.Name) -TestResolvable { param($name) [bool](Get-Command $name -ErrorAction SilentlyContinue) }
$planText = ($plan | ForEach-Object { if ($_.Reason -eq "dependency") { "$($_.Tool.Name) (dependency)" } else { $_.Tool.Name } }) -join ", "
Write-Log -Tag "bootstrap" -Message "Plan: $planText"

$bootstrapStopwatch = [System.Diagnostics.Stopwatch]::StartNew()
$results = [ordered]@{}

# --- Stage: environment variables (always first - nothing downstream works without $DOTFILES) ---
Invoke-Stage -Name "environment variables" -Action {
  Set-UserEnvVar -Name "DOTFILES" -Value $RepoRoot
  # Cross-tool opt-out convention (https://consoledonottrack.com), honored by
  # gh and lazysql among others. Each tool's install.ps1 also sets its own
  # explicit switch, so running one install on its own is just as quiet.
  Set-UserEnvVar -Name "DO_NOT_TRACK" -Value "1"
  # PowerShell 7's own telemetry and update notification (about_Telemetry,
  # about_Update_Notifications). Read only when pwsh starts, so prereq sets
  # them first; set here too for machines bootstrapped before that.
  Set-UserEnvVar -Name "POWERSHELL_TELEMETRY_OPTOUT" -Value "1"
  Set-UserEnvVar -Name "POWERSHELL_UPDATECHECK" -Value "Off"
  # PowerShell 7 itself is installed by prereq (PWSH__VERSION, pins.psd1);
  # this only reports a pwsh that is not the pinned one.
  $pwshPin = "$($AppConfig['PWSH__VERSION'])".Trim()
  $pwshNow = $PSVersionTable.PSVersion.ToString()
  if ($pwshPin -and $pwshNow -ne $pwshPin) {
    Write-Log -Tag "bootstrap" -Level "WARN" -Message "Running under pwsh $pwshNow ($((Get-Process -Id $PID).Path)), but PWSH__VERSION=$pwshPin. Re-run the prereq script (it installs the pinned copy; a pwsh installed outside this repo must be uninstalled first)."
  } else {
    Write-Log -Tag "bootstrap" -Message "OK   pwsh $pwshNow"
  }
  if ($IsWindows) {
    Set-UserEnvVar -Name "XDG_CONFIG_HOME" -Value (Join-Path $env:USERPROFILE ".config")
    Set-UserEnvVar -Name "XDG_DATA_HOME"   -Value (Join-Path $env:USERPROFILE ".local\share")
    Set-UserEnvVar -Name "XDG_CACHE_HOME"  -Value (Join-Path $env:USERPROFILE ".cache")
    Set-UserEnvVar -Name "XDG_STATE_HOME"  -Value (Join-Path $env:USERPROFILE ".local\state")
    # Windows' curl.exe: don't fail when the revocation server is unreachable
    # (proxy / SSL inspection). Used by nvim-treesitter, Mason and others.
    Set-CurlRevokeBestEffort -Path (Join-Path $env:USERPROFILE ".curlrc")
  }
  if ($IsLinux) {
    Write-Log -Tag "bootstrap" -Message "Linux: leaving XDG_* vars alone (tools default to ~/.config etc. on their own)"
  }
} | Out-Null

# --- Windows long paths (read-only check, never written) ---------------------
if ($IsWindows) {
  Invoke-Stage -Name "long paths check" -ContinueOnError -Action { Test-WindowsLongPaths | Out-Null } | Out-Null
}

# --- Tool stages, canonical order. Hard tools (mise, git) abort the run on
# failure - or if their command isn't resolvable afterwards; everything else
# is soft: failures are logged and the run keeps going. -------------------
# Stage actions are plain scriptblocks that get their values as arguments
# (Invoke-Stage -ArgumentList), never .GetNewClosure(): a closure's module
# scope holds its own copy of $LASTEXITCODE, which native commands do not
# update, so once any program had run (mise's stage) every later stage read
# a frozen 0 - no `if ($LASTEXITCODE -ne 0)` check in an install script or
# in Invoke-ExternalCommand ever saw a failure. Found when git's
# GIT__SSL_VERIFY check "removed" a key that was not there.
$declarativeAction = { param($Entry, $Root) Install-CatalogTool -Entry $Entry -RepoRoot $Root }
$scriptedAction = { param($Script, $ScriptArgs) & $Script @ScriptArgs }
$reinstallAction = {
  param($Entry, $MiseBefore, $Install, $InstallArgs)
  # Reinstall = mise re-downloads what it already has for this tool, then
  # the normal stage runs (it is idempotent, so config files are re-checked
  # and re-deployed if they differ). A tool mise does not manage just
  # re-runs its stage.
  if (@($Entry.MiseTools | Where-Object { $MiseBefore.ContainsKey($_) }).Count -gt 0) { Invoke-MiseReinstall -Entry $Entry -MiseTools $MiseBefore }
  else { Write-Log -Tag "bootstrap" -Message "$($Entry.Name): not managed by mise - reinstall re-runs its stage" }
  & $Install @InstallArgs
}
foreach ($step in $plan) {
  $entry = $step.Tool
  $reinstallThis = $Reinstall -and $step.Reason -eq "selected"
  if ($entry.Declarative) {
    # Declarative entry (Mise/Env/Sync in catalog.psd1): the generic installer.
    $action = $declarativeAction; $actionArgs = @($entry, $RepoRoot)
    $source = "catalog.psd1"
  } else {
    $action = $scriptedAction; $actionArgs = @((Join-Path $RepoRoot $entry.Folder $entry.Script), $entry.Arguments)
    $source = "$($entry.Folder)/$($entry.Script)"
  }
  if ($reinstallThis) {
    $actionArgs = @($entry, $miseBefore, $action, $actionArgs)
    $action = $reinstallAction
  }

  if ($entry.Hard) {
    Invoke-Stage -Name $entry.Name -Action $action -ArgumentList $actionArgs | Out-Null
    $cmd = Get-Command $entry.Name -ErrorAction SilentlyContinue
    if (-not $cmd) {
      throw "$($entry.Name) did not install correctly - '$($entry.Name)' not found on PATH after $source ran"
    }
    Write-Log -Tag "bootstrap" -Message "$($entry.Name) executable: $($cmd.Source)"
    $results[$entry.Name] = $true
  } else {
    $results[$entry.Name] = Invoke-Stage -Name $entry.Name -Action $action -ArgumentList $actionArgs -ContinueOnError
  }
}

$bootstrapStopwatch.Stop()

Write-Log -Tag "bootstrap" -Message ""
Write-Log -Tag "bootstrap" -Message "===== Summary (total elapsed $([math]::Round($bootstrapStopwatch.Elapsed.TotalSeconds, 3))s) ====="
$failedStages = @()
foreach ($stageName in $results.Keys) {
  $status = "OK"
  if (-not $results[$stageName]) {
    $status = "FAILED"
    $failedStages += $stageName
  }
  Write-Log -Tag "bootstrap" -Message "  $stageName : $status"
}

if ($failedStages.Count -gt 0) {
  Write-Log -Tag "bootstrap" -Level "ERROR" -Message "Done, but $($failedStages.Count) stage(s) failed: $($failedStages -join ', '). Scroll up to the matching 'Stage FAILED' line for each to see why."
} else {
  Write-Log -Tag "bootstrap" -Message "Done, all stages succeeded. Open a NEW terminal so the updated PATH/env vars take effect."
}
