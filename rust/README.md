# rust

**English** · [Español](README.es.md)

One pinned Rust toolchain via mise (`RUST__VERSION`), its extra targets
(`RUST__TARGETS`) and, on Windows, the C/C++ build tools it links with
(`RUST__BUILD_TOOLS`). Set them in `application.properties` (defaults in
`defaults.properties`), then run `pwsh ./main.ps1 -Tool rust`.

## Build tools on Windows (`RUST__BUILD_TOOLS`)

| Value            | Toolchain   | What the rust stage does                                                                                                               |
| ---------------- | ----------- | -------------------------------------------------------------------------------------------------------------------------------------- |
| `auto` (default) | MSVC or GNU | MSVC when the Visual Studio Build Tools are installed; else installs them (UAC prompt) if you are an administrator; else GNU + WinLibs |
| `msvc`           | MSVC        | Same as `auto`, but fails instead of falling back to GNU when you are not an administrator                                             |
| `gnu`            | GNU         | Never MSVC: GNU toolchain + the pinned WinLibs GCC                                                                                     |

- **Administrator** means a member of the local Administrators group,
  elevated or not (checked with `whoami /groups`, no elevation needed). Only
  the Build Tools installer runs elevated; declining its UAC prompt falls
  back to GNU under `auto`.
- **MSVC install**: Microsoft's fixed-version `vs_BuildTools.exe` for
  `RUST__MSVC_VERSION` (default `18.11.6`, the LTSC channel: fixes only,
  longer support), listed in `pins.psd1` with its SHA-256, run only when
  that hash matches and its signature is valid and from Microsoft
  Corporation (`Microsoft.VisualStudio.Workload.VCTools`). Build Tools that
  were already installed are kept as they are; the rust stage logs a WARN
  when their version is not the pinned one (changing it needs the Visual
  Studio Installer and admin). To move to a new release, take the Build
  Tools link from the "Fixed-version Bootstrappers" table of the
  [Visual Studio release history](https://learn.microsoft.com/en-us/visualstudio/releases/2026/release-history)
  (the 64-hex segment of the URL is the file's SHA-256), add it to
  `pins.psd1` and change `RUST__MSVC_VERSION`.
- **GNU**: the pinned WinLibs GCC (`pins.psd1`, SHA-256 verified) goes to
  `<INSTALL_DIR>/winlibs/<version>` and reaches the `cc` crate (ring,
  rquickjs, ...) through `CC_x86_64_pc_windows_gnu`,
  `CXX_x86_64_pc_windows_gnu` and `AR_x86_64_pc_windows_gnu`. It is not put
  on PATH, and MSVC builds never read those variables.
- Switching from GNU to MSVC uninstalls the GNU toolchain (only one is
  kept); the extracted WinLibs stays until you delete it.

## Build Tools license

The Build Tools follow the Visual Studio license, not a separate free one.
Summary (read the license itself before relying on it): an individual
developer, open-source work, classroom learning and academic research may
use it with a Community-level license; an "enterprise" organization (more
than 250 PCs or users, or more than USD 1 million annual revenue) needs a
paid Visual Studio subscription for other work. What you compile is yours:
the license covers the tools, not your output (only redistributed Microsoft
runtime files such as vcruntime have conditions). If this is unclear for
your employer, use `RUST__BUILD_TOOLS=gnu`.

## Commands

| Command                            | Action                                           |
| ---------------------------------- | ------------------------------------------------ |
| `pwsh ./main.ps1 -Tool rust`       | Install/refresh the pinned toolchain and tools   |
| `rustup show`                      | Active toolchain and installed targets           |
| `rustup target list --installed`   | Targets of the active toolchain                  |
| `mise ls rust`                     | Rust versions mise manages                       |
