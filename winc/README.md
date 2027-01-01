# Winc — cheat sheet

**English** · [Español](README.es.md)

On by default, Windows only (`WINC__INSTALL=true`): part of the dashboard's `I` and `-All`; set `WINC__INSTALL=false` in `application.properties` to leave it out.
[Winc](https://github.com/DEEIX-AI/Winc) is a native code editor written in
Rust with its own UI toolkit (GPL-3.0, first released November 2026). It has
built-in Git, a terminal, a Markdown preview (pulldown-cmark, with math and
Mermaid; `Ctrl` + wheel zooms images and SVG) and an optional language
server client.

It is installed through mise's generic `github:` backend: Winc is in neither
mise's registry nor aqua, so the portable `.zip` is downloaded without a
checksum check. Everything below goes through mise, never through Winc's own
setup `.exe` or `.msi`.

## What the install does

| Step          | What                                                                                                                                                                                                                      |
| ------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Install       | `mise use --global github:DEEIX-AI/Winc` with a `postinstall` hook (portable `Winc-<v>-windows-x64-portable.zip`; `bin\winc.cmd` goes on PATH)                                                                            |
| Data folder   | The hook deletes the portable `data` folder next to `winc.exe` after every install and `mise upgrade`; the stage also removes one left by an older install (backed up to `BACKUP_DIR` when it holds more than its README) |
| Update checks | `update.autoCheck: false` and `plugins.checkUpdates: false` in `%APPDATA%\winc\config.json`; other keys are kept                                                                                                          |
| Font sizes    | `editor.size`, `ui.size`, `markdown.size` and `terminal.size` at Winc's defaults, only when missing (see [Font sizes](#font-sizes))                                                                                       |

While the `data` folder exists, Winc keeps its settings, recent folders and
unsaved-change backups in it: inside mise's per-version folder, which an
upgrade replaces. Without it Winc uses `%APPDATA%\winc` and
`%LOCALAPPDATA%\winc`, which every version shares, so **your settings stay
the same across upgrades**. The hook lives in mise's global config:

```toml
"github:DEEIX-AI/Winc" = { version = "latest", postinstall = "pwsh -NoProfile -Command Remove-Item ... 'data' ...; exit 0" }
```

If Winc is running, the stage skips its own data-folder and settings steps
with a WARN: quit it and re-run.

## Install, update, remove

| Command                                    | Action                                                                               |
| ------------------------------------------ | ------------------------------------------------------------------------------------ |
| `pwsh ./main.ps1 -Tool winc`               | Install (newest release), remove the portable data folder, turn off update checks    |
| `winc <folder>`                            | Open a folder (new terminal after the first install)                                 |
| `winc file:line`                           | Open a file at a line                                                                |
| `mise outdated github:DEEIX-AI/Winc`       | Show whether a newer release exists; installs nothing                                |
| `mise upgrade github:DEEIX-AI/Winc`        | Update to the newest release (the hook removes its `data` folder; settings are kept) |
| `mise unuse --global github:DEEIX-AI/Winc` | Remove: drops it from mise's global config and uninstalls it                         |

mise holds back releases younger than
`minimum_release_age` (24h by default), so `mise outdated` can lag a day
behind GitHub.

## Settings and data

| Path                          | What                                                 |
| ----------------------------- | ---------------------------------------------------- |
| `%APPDATA%\winc\config.json`  | User settings (JSONC; Settings > Global Config File) |
| `%APPDATA%\winc`              | Settings and recent folders                          |
| `%LOCALAPPDATA%\winc`         | Unsaved-change backups and other state               |
| `<project>\.winc\config.json` | Project settings (format, LSP choice, window color)  |

This stage rewrites `config.json` only when one of its two keys differs; the
previous file is backed up first, and comments in it are not kept.
`mise unuse` removes only the program. To remove your settings too (pwsh):
`Remove-Item -Recurse -Force "$env:APPDATA\winc", "$env:LOCALAPPDATA\winc"`.

## Font sizes

The install writes the four sizes into `%APPDATA%\winc\config.json` with
Winc's own defaults, so they are visible and easy to change. It only adds a
key that is missing: a size you already set (by hand or in Settings) is never
overwritten, also on re-runs. Defaults and ranges from Winc's source at
v0.4.0; a value outside its range is reported as a config problem.

| Key             | What                        | Written | Range   | Settings page          |
| --------------- | --------------------------- | ------- | ------- | ---------------------- |
| `editor.size`   | Code editor                 | 12      | 8 to 32 | Editor > Font Size     |
| `ui.size`       | Interface (menus, sidebars) | 13      | 8 to 24 | Appearance > Font Size |
| `markdown.size` | Markdown preview body       | 15      | 8 to 32 | Markdown > Font Size   |
| `terminal.size` | Built-in terminal           | 12      | 8 to 32 | Terminal > Font Size   |

Without `markdown.size` Winc sizes the preview as editor size × 16/13
(15 for 12); once the key is set, it no longer follows the editor size.
`ui.zoom` (70 to 200, percent) scales the whole window instead.

### Where to change them

| Where                         | How                                                                                                    |
| ----------------------------- | ------------------------------------------------------------------------------------------------------ |
| Settings window               | `Ctrl+Alt+S` (default IDEA keymap; `Ctrl+,` with the VS Code keymap), or `Ctrl+Shift+A` and `Settings` |
| Config file from inside Winc  | Settings > General > Global Config File > Open, or `Ctrl+Shift+A` and `Open Global Config File`        |
| Config file from outside Winc | `%APPDATA%\winc\config.json` (JSONC: comments and trailing commas allowed)                             |
| Editor size only              | Increase/Decrease Font Size (`Shift+Alt+.` / `Shift+Alt+,`)                                            |

`Ctrl+Alt+S` is `AltGr+S` on the US-International layout: if it types `ß`
instead, use `Ctrl+Shift+A`. Saving `config.json` inside Winc applies it at
once. When Settings rewrites a file that holds comments, Winc first saves it
as `config.json.bak` next to it.

To set all four to one value, quit Winc and run (pwsh; other keys are kept,
comments are not):

```powershell
$size = 19
$path = Join-Path $env:APPDATA "winc" "config.json"
$config = if (Test-Path $path) { Get-Content $path -Raw | ConvertFrom-Json -AsHashtable } else { [ordered]@{} }
foreach ($section in "editor", "ui", "markdown", "terminal") {
  if ($config[$section] -isnot [System.Collections.IDictionary]) { $config[$section] = [ordered]@{} }
  $config[$section]["size"] = $size
}
New-Item -ItemType Directory -Force -Path (Split-Path $path) | Out-Null
$config | ConvertTo-Json -Depth 64 | Set-Content $path -Encoding utf8NoBOM
```

## Java and Maven

Not set up by this stage. Winc ships no language servers and no Java
debugger. jdtls can be added by hand as a custom command (`lsp.commands` in
`config.json`), and the `winc.java` / `winc.maven` plugins run `javac`,
JShell and Maven goals. Lombok is not covered by Winc's manual. For Java
work use IntelliJ, VS Code or RSCode ([`vscode/README.md`](../vscode/README.md)).

## Not checked

- Which asset mise's `github:` backend picks on Linux (the release also ships
  a bare `winc-server` binary), hence Windows only.
- Winc's behavior after the `data` folder is removed was taken from the
  archive's `data\README.txt` and the manual, and the font sizes from its
  source; the editor window was not opened here.
