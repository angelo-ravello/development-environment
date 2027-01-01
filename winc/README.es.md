# Winc — guía rápida

[English](README.md) · **Español**

Activada por defecto, solo Windows (`WINC__INSTALL=true`): forma parte de la `I` del dashboard y de `-All`; pon `WINC__INSTALL=false` en `application.properties` para dejarla fuera.
[Winc](https://github.com/DEEIX-AI/Winc) es un editor de código nativo
escrito en Rust con su propio toolkit de interfaz (GPL-3.0, primera versión en
noviembre de 2026). Trae Git integrado, una terminal, preview de Markdown
(pulldown-cmark, con matemática y Mermaid; `Ctrl` + rueda hace zoom en
imágenes y SVG) y un cliente opcional de servidores de lenguaje.

Se instala con el backend genérico `github:` de mise: Winc no está en el
registry de mise ni en aqua, así que el `.zip` portable se descarga sin
verificar checksum. Todo lo de abajo pasa por mise, nunca por el `.exe` o
`.msi` de instalación de Winc.

## Qué hace la instalación

| Paso                        | Qué                                                                                                                                                                                                                                                  |
| --------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Instalación                 | `mise use --global github:DEEIX-AI/Winc` con un hook `postinstall` (`Winc-<v>-windows-x64-portable.zip` portable; `bin\winc.cmd` queda en el PATH)                                                                                                   |
| Carpeta de datos            | El hook elimina la carpeta portable `data` junto a `winc.exe` después de cada instalación y cada `mise upgrade`; la etapa también elimina la que haya dejado una instalación anterior (con respaldo en `BACKUP_DIR` si tiene algo más que su README) |
| Búsqueda de actualizaciones | `update.autoCheck: false` y `plugins.checkUpdates: false` en `%APPDATA%\winc\config.json`; las demás claves se conservan                                                                                                                             |
| Tamaños de letra            | `editor.size`, `ui.size`, `markdown.size` y `terminal.size` con los valores por defecto de Winc, solo si faltan (ver [Tamaños de letra](#tamaños-de-letra))                                                                                          |

Mientras exista la carpeta `data`, Winc guarda ahí su configuración, las
carpetas recientes y los respaldos de cambios sin guardar: dentro de la
carpeta por versión de mise, que un upgrade reemplaza. Sin ella, Winc usa
`%APPDATA%\winc` y `%LOCALAPPDATA%\winc`, que comparten todas las versiones,
así que **tu configuración se mantiene igual entre upgrades**. El hook vive en
la configuración global de mise:

```toml
"github:DEEIX-AI/Winc" = { version = "latest", postinstall = "pwsh -NoProfile -Command Remove-Item ... 'data' ...; exit 0" }
```

Si Winc está abierto, la etapa salta sus propios pasos de carpeta de datos y
configuración con un WARN: ciérralo y vuelve a ejecutar.

## Instalar, actualizar, eliminar

| Comando                                    | Acción                                                                                             |
| ------------------------------------------ | -------------------------------------------------------------------------------------------------- |
| `pwsh ./main.ps1 -Tool winc`               | Instala (release más nueva), elimina la carpeta portable de datos y apaga las actualizaciones      |
| `winc <folder>`                            | Abre una carpeta (terminal nueva después de la primera instalación)                                |
| `winc file:line`                           | Abre un archivo en una línea                                                                       |
| `mise outdated github:DEEIX-AI/Winc`       | Muestra si hay una release más nueva; no instala nada                                              |
| `mise upgrade github:DEEIX-AI/Winc`        | Actualiza a la release más nueva (el hook elimina su carpeta `data`; la configuración se conserva) |
| `mise unuse --global github:DEEIX-AI/Winc` | Elimina: lo quita de la configuración global de mise y lo desinstala                               |

mise retiene las releases más nuevas que `minimum_release_age` (24 h por
defecto), así que `mise outdated` puede ir un día detrás de GitHub.

## Configuración y datos

| Ruta                          | Qué                                                                  |
| ----------------------------- | -------------------------------------------------------------------- |
| `%APPDATA%\winc\config.json`  | Configuración de usuario (JSONC; Settings > Global Config File)      |
| `%APPDATA%\winc`              | Configuración y carpetas recientes                                   |
| `%LOCALAPPDATA%\winc`         | Respaldos de cambios sin guardar y otro estado                       |
| `<project>\.winc\config.json` | Configuración del proyecto (formato, servidor LSP, color de ventana) |

Esta etapa reescribe `config.json` solo cuando una de sus dos claves es
distinta; antes respalda el archivo anterior, y los comentarios no se
conservan. `mise unuse` elimina solo el programa. Para eliminar también tu
configuración (pwsh):
`Remove-Item -Recurse -Force "$env:APPDATA\winc", "$env:LOCALAPPDATA\winc"`.

## Tamaños de letra

La instalación escribe los cuatro tamaños en `%APPDATA%\winc\config.json`
con los valores por defecto de Winc, para que estén a la vista y sean fáciles
de cambiar. Solo agrega una clave que falte: un tamaño que ya definiste (a
mano o en Settings) nunca se sobrescribe, tampoco al volver a ejecutarla.
Valores por defecto y rangos del código de Winc en v0.4.0; un valor fuera de
rango se reporta como problema de configuración.

| Clave           | Qué                                | Se escribe | Rango  | Página de Settings     |
| --------------- | ---------------------------------- | ---------- | ------ | ---------------------- |
| `editor.size`   | Editor de código                   | 12         | 8 a 32 | Editor > Font Size     |
| `ui.size`       | Interfaz (menús, barras laterales) | 13         | 8 a 24 | Appearance > Font Size |
| `markdown.size` | Cuerpo del preview de Markdown     | 15         | 8 a 32 | Markdown > Font Size   |
| `terminal.size` | Terminal integrada                 | 12         | 8 a 32 | Terminal > Font Size   |

Sin `markdown.size`, Winc calcula el preview como tamaño del editor × 16/13
(15 para 12); una vez definida la clave, ya no sigue al tamaño del editor.
`ui.zoom` (70 a 200, en porcentaje) escala la ventana entera en su lugar.

### Dónde cambiarlos

| Dónde                            | Cómo                                                                                                            |
| -------------------------------- | --------------------------------------------------------------------------------------------------------------- |
| Ventana de Settings              | `Ctrl+Alt+S` (keymap IDEA, el predeterminado; `Ctrl+,` con el keymap de VS Code), o `Ctrl+Shift+A` y `Settings` |
| Archivo de configuración en Winc | Settings > General > Global Config File > Open, o `Ctrl+Shift+A` y `Open Global Config File`                    |
| Archivo fuera de Winc            | `%APPDATA%\winc\config.json` (JSONC: admite comentarios y comas finales)                                        |
| Solo el tamaño del editor        | Increase/Decrease Font Size (`Shift+Alt+.` / `Shift+Alt+,`)                                                     |

En el teclado US-International, `Ctrl+Alt+S` es `AltGr+S`: si escribe `ß`,
usa `Ctrl+Shift+A`. Guardar `config.json` dentro de Winc lo aplica al
instante. Cuando Settings reescribe un archivo con comentarios, Winc primero
lo guarda como `config.json.bak` en la misma carpeta.

Para poner los cuatro en un mismo valor, cierra Winc y ejecuta (pwsh; las
demás claves se conservan, los comentarios no):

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

## Java y Maven

Esta etapa no los configura. Winc no trae servidores de lenguaje ni debugger
de Java. jdtls se puede agregar a mano como comando personalizado
(`lsp.commands` en `config.json`), y los plugins `winc.java` / `winc.maven`
ejecutan `javac`, JShell y goals de Maven. El manual de Winc no cubre
Lombok. Para trabajar con Java usa IntelliJ, VS Code o RSCode
([`vscode/README.es.md`](../vscode/README.es.md)).

## No verificado

- Qué asset elige el backend `github:` de mise en Linux (la release también
  trae un binario `winc-server` suelto); por eso es solo Windows.
- El comportamiento de Winc sin la carpeta `data` se tomó del
  `data\README.txt` del archivo y del manual, y los tamaños de letra de su
  código; aquí no se abrió la ventana del editor.
