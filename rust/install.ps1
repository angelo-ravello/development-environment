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
# Toolchain flavour and C/C++ build tools (Windows), from RUST__BUILD_TOOLS
# (auto | msvc | gnu, empty = auto; decided by Get-RustBuildToolsPlan):
#   - MSVC (`*-pc-windows-msvc`) needs Microsoft's link.exe (Visual Studio
#     Build Tools, C++ workload). Without it rustc finds coreutils' or Git's
#     `link` on PATH and fails with "extra operand". auto/msvc use it when
#     vswhere finds it; when it is missing and the user is an administrator
#     (Test-UserIsAdministrator), Install-MsvcBuildTools installs it through
#     a UAC prompt (signature-checked Microsoft bootstrapper). A declined or
#     failed install falls back to GNU under auto, and fails under msvc.
#   - GNU (`<version>-x86_64-pc-windows-gnu`) links with its own bundled
#     MinGW, but crates with C code (ring, rquickjs, ...) need a C compiler:
#     the pinned WinLibs GCC (pins.psd1, SHA-256 verified) is extracted to
#     <INSTALL_DIR>/winlibs/<version> and handed to the cc crate through
#     CC_/CXX_/AR_x86_64_pc_windows_gnu user variables. Nothing goes on
#     PATH (WinLibs also ships cmake, ninja, strings, iconv... that would
#     shadow other tools) and MSVC builds never see those variables.
# mise's core:rust backend accepts the full gnu toolchain name as the
# version and keeps the toolchains in rustup (~/.rustup), linking them from
# its installs dir.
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
$buildToolsMode = Get-ToolVersionPin -Key "RUST__BUILD_TOOLS"
$hasMsvc = Test-MsvcBuildTools
$isAdmin = $false
if ($IsWindows -and -not $hasMsvc) { $isAdmin = Test-UserIsAdministrator }
$buildPlan = Get-RustBuildToolsPlan -Mode $buildToolsMode -HasMsvc $hasMsvc -IsAdmin $isAdmin
Write-Log -Tag "rust" -Message "Build tools: $($buildPlan.Reason)"
$paths = Get-BootstrapPaths

if ($hasMsvc -and $buildPlan.Flavor -eq "msvc") {
  # Installed before (by hand, by IT or by an earlier run): used as it is.
  # Moving it to another version needs admin and the Visual Studio
  # Installer, so this only reports a difference from the pin.
  $msvcPin = Get-Pin -Name "MsvcBuildTools" -AllowUnlisted
  $msvcHave = Get-MsvcBuildToolsVersion
  if ($msvcHave -and $msvcHave -ne $msvcPin.Version) {
    Write-Log -Tag "rust" -Level "WARN" -Message "MSVC build tools $msvcHave are installed, not the pinned $($msvcPin.Key)=$($msvcPin.Version): kept as they are (change them with the Visual Studio Installer, or pin $msvcHave)."
  } else {
    Write-Log -Tag "rust" -Message "MSVC build tools $msvcHave (pinned $($msvcPin.Key)=$($msvcPin.Version)): OK"
  }
}

if ($buildPlan.InstallMsvc) {
  try {
    Install-MsvcBuildTools -DownloadsDir $paths.DownloadsDir -Pin (Get-Pin -Name "MsvcBuildTools")
  } catch {
    if ("$buildToolsMode".Trim().ToLowerInvariant() -eq "msvc") { throw }
    Write-Log -Tag "rust" -Level "WARN" -Message "MSVC build tools not installed ($($_.Exception.Message)). Falling back to the GNU toolchain + WinLibs GCC; re-run the rust stage to try again."
    $buildPlan = Get-RustBuildToolsPlan -Mode "gnu"
  }
}

if ($buildPlan.InstallMingw) {
  $pin = Get-Pin -Name "WinLibs"
  $winlibsRoot = Join-Path $paths.InstallDir "winlibs"
  $dest = Join-Path $winlibsRoot $pin.Version
  Install-PinnedZip -Pin $pin -DestDir $dest -DownloadsDir $paths.DownloadsDir -Tag "rust"
  $gcc = Join-Path $dest "mingw64" "bin" "gcc.exe"
  if (-not (Test-Path -LiteralPath $gcc -PathType Leaf)) {
    $gcc = Get-ChildItem -LiteralPath $dest -Recurse -Filter "gcc.exe" -File | Select-Object -First 1 -ExpandProperty FullName
  }
  if (-not $gcc) { throw "gcc.exe not found under $dest" }
  $bin = Split-Path -Parent $gcc
  Set-UserEnvVar -Name "CC_x86_64_pc_windows_gnu" -Value $gcc
  Set-UserEnvVar -Name "CXX_x86_64_pc_windows_gnu" -Value (Join-Path $bin "g++.exe")
  Set-UserEnvVar -Name "AR_x86_64_pc_windows_gnu" -Value (Join-Path $bin "ar.exe")
  Invoke-ExternalCommand -Exe $gcc -Arguments @("--version") -Label "gcc --version"
  # Older pinned versions are removed once the current one is in place.
  foreach ($old in @(Get-ChildItem -LiteralPath $winlibsRoot -Directory | Where-Object { $_.Name -ne $pin.Version })) {
    Write-Log -Tag "rust" -Message "Removing old WinLibs $($old.Name)"
    Remove-Item -LiteralPath $old.FullName -Recurse -Force
  }
}

$wanted = Get-RustToolchainName -Version $version -HasMsvc ($buildPlan.Flavor -ne "gnu")
Write-Log -Tag "rust" -Message "Toolchain: $wanted"

# --- 2. Install + global default ---
# A mise install whose name starts with the wanted one (the gnu toolchain of
# the same version when MSVC is wanted) would satisfy `mise use` as it is, so
# it goes first (Get-RustCleanupPlan, Conflicts).
$conflicts = @((Get-RustCleanupPlan -MiseVersions @(Get-MiseInstalled -Tool "rust" | ForEach-Object { [string]$_.version }) -Wanted $wanted).Conflicts)
foreach ($v in $conflicts) {
  Write-Log -Tag "rust" -Message "Uninstalling rust@$v first: mise would take it as rust@$wanted"
  Invoke-ExternalCommand -Exe "mise" -Arguments @("uninstall", "rust@$v") -Label "mise uninstall rust@$v"
}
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
