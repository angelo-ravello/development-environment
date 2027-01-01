#Requires -Version 7.0
# Installs ONE Rust toolchain via mise, pinned to an exact version, and
# removes every other one. Runs under pwsh7 on both Windows and Linux. No
# config files to deploy for this tool.
#
# Version: RUST__VERSION in application.properties (optional, exact x.y.z,
# e.g. 1.101.0). Empty = the newest stable at install time (`mise latest
# rust`), which is then pinned as that exact version too, so a re-run never
# moves on its own: bump RUST__VERSION (or empty it and re-run) to upgrade.
#
# Toolchain flavour (Windows): `*-pc-windows-msvc` needs Microsoft's
# link.exe (Visual Studio / Build Tools, C++ workload). Without it rustc
# finds coreutils' or Git's `link` on PATH and fails with "extra operand", so
# the GNU toolchain (`<version>-x86_64-pc-windows-gnu`, ships its own MinGW
# linker) is used instead. mise's core:rust backend accepts that full
# toolchain name as the version and keeps the toolchains in rustup
# (~/.rustup), linking them from its installs dir.
#
# Cleanup: every other mise rust install is `mise uninstall`ed (that also
# runs `rustup toolchain uninstall`), then numbered rustup toolchains left
# over from before (installed outside mise) are removed with rustup.
# Channel toolchains (stable, beta, nightly...) are kept: a project's
# rust-toolchain.toml may ask for them. rustup's default is set to the
# pinned toolchain, so `cargo` outside mise's shims matches too.
#
# Targets: RUST__TARGETS (optional, comma-separated, e.g.
# aarch64-linux-android,x86_64-linux-android) are added to the pinned
# toolchain with `rustup target add` (a no-op when already there), so a new
# RUST__VERSION comes with the same cross-compilation targets. A target
# dropped from the list is not removed from the toolchain.
$ErrorActionPreference = "Stop"
. (Join-Path $PSScriptRoot ".." "lib" "common.ps1")

# --- 1. Resolve the version and toolchain name ---
$version = Get-ToolVersionPin -Key "RUST__VERSION"
if (-not $version) {
  $version = ((& mise latest rust) | Select-Object -Last 1).Trim()
  if ($LASTEXITCODE -ne 0 -or $version -notmatch '^[0-9]+\.[0-9]+\.[0-9]+$') { throw "mise latest rust failed (exit code $LASTEXITCODE, output '$version')" }
  Write-Log -Tag "rust" -Message "RUST__VERSION is empty: pinning the newest stable, $version"
}
$hasMsvc = Test-MsvcBuildTools
$wanted = Get-RustToolchainName -Version $version -HasMsvc $hasMsvc
if ($IsWindows -and -not $hasMsvc) {
  Write-Log -Tag "rust" -Message "MSVC build tools not found: using the GNU toolchain ($wanted)"
}

# --- 2. Install + global default ---
Invoke-ExternalCommand -Exe "mise" -Arguments @("use", "--global", "rust@$wanted") -Label "mise use --global rust@$wanted"

$rustup = Get-Command rustup -ErrorAction SilentlyContinue
if ($rustup) {
  Invoke-ExternalCommand -Exe $rustup.Source -Arguments @("default", $wanted) -Label "rustup default $wanted"
} else {
  Write-Log -Tag "rust" -Level "WARN" -Message "rustup not found on PATH: its default toolchain was not changed (mise's shims still use $wanted)."
}

$targets = @((Get-ToolVersionPin -Key "RUST__TARGETS") -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ } | Select-Object -Unique)
if ($targets.Count -gt 0) {
  if (-not $rustup) { throw "RUST__TARGETS is set ($($targets -join ', ')) but rustup is not on PATH to add them." }
  Invoke-ExternalCommand -Exe $rustup.Source -Arguments (@("target", "add", "--toolchain", $wanted) + $targets) -Label "rustup target add $($targets -join ' ')"
}

# --- 3. Uninstall the other toolchains (after the new one is in place) ---
$miseVersions = @(Get-MiseInstalled -Tool "rust" | ForEach-Object { [string]$_.version })
$plan = Get-RustCleanupPlan -MiseVersions $miseVersions -Wanted $wanted
foreach ($v in $plan.Mise) {
  Write-Log -Tag "rust" -Message "Uninstalling rust@$v (not the pinned $wanted)"
  try {
    Invoke-ExternalCommand -Exe "mise" -Arguments @("uninstall", "rust@$v") -Label "mise uninstall rust@$v"
  } catch {
    Write-Log -Tag "rust" -Level "WARN" -Message "Could not uninstall rust@${v}: $($_.Exception.Message). Continuing; run 'mise uninstall rust@$v' by hand."
  }
}
$leftovers = @()
if ($rustup) {
  $toolchains = @(& $rustup.Source toolchain list | ForEach-Object { ($_ -split '\s+')[0] } | Where-Object { $_ })
  $leftovers = @((Get-RustCleanupPlan -RustupToolchains $toolchains -Wanted $wanted).Rustup)
  $channels = @($toolchains | Where-Object { $_ -notmatch '^[0-9]+\.[0-9]+(\.[0-9]+)?-' })
  if ($channels.Count -gt 0) { Write-Log -Tag "rust" -Message "Keeping channel toolchains: $($channels -join ', ')" }
}
foreach ($t in $leftovers) {
  Write-Log -Tag "rust" -Message "Uninstalling rustup toolchain $t (not the pinned $wanted)"
  try {
    Invoke-ExternalCommand -Exe $rustup.Source -Arguments @("toolchain", "uninstall", $t) -Label "rustup toolchain uninstall $t"
  } catch {
    Write-Log -Tag "rust" -Level "WARN" -Message "Could not uninstall toolchain ${t}: $($_.Exception.Message). Continuing."
  }
}
if ($plan.Mise.Count -eq 0 -and $leftovers.Count -eq 0) { Write-Log -Tag "rust" -Message "Nothing to uninstall" }

# --- 4. Verify ---
Invoke-ExternalCommand -Exe "mise" -Arguments @("exec", "rust@$wanted", "--", "rustc", "--version") -Label "rustc --version"
