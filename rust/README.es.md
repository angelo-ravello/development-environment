# rust

[English](README.md) · **Español**

Un toolchain de Rust fijo vía mise (`RUST__VERSION`), sus targets extra
(`RUST__TARGETS`) y, en Windows, las herramientas de compilación C/C++ con
las que enlaza (`RUST__BUILD_TOOLS`). Configúralos en
`application.properties` (valores por defecto en `defaults.properties`) y
ejecuta `pwsh ./main.ps1 -Tool rust`.

## Herramientas de compilación en Windows (`RUST__BUILD_TOOLS`)

| Valor                | Toolchain  | Qué hace la etapa rust                                                                                                                |
| -------------------- | ---------- | ------------------------------------------------------------------------------------------------------------------------------------- |
| `auto` (por defecto) | MSVC o GNU | MSVC si las Visual Studio Build Tools están instaladas; si no, las instala (aviso de UAC) si eres administrador; si no, GNU + WinLibs |
| `msvc`               | MSVC       | Igual que `auto`, pero falla en lugar de volver a GNU cuando no eres administrador                                                    |
| `gnu`                | GNU        | Nunca MSVC: toolchain GNU + el GCC de WinLibs fijado                                                                                  |

- **Administrador** significa miembro del grupo local Administrators,
  elevado o no (se verifica con `whoami /groups`, sin elevar). Solo el
  instalador de las Build Tools se ejecuta elevado; si rechazas su aviso de
  UAC, `auto` vuelve a GNU.
- **Instalación de MSVC**: el `vs_BuildTools.exe` de versión fija de
  Microsoft para `RUST__MSVC_VERSION` (por defecto `18.11.6`, el canal LTSC:
  solo correcciones, soporte más largo), listado en `pins.psd1` con su
  SHA-256, que solo se ejecuta si ese hash coincide y su firma es válida y
  de Microsoft Corporation (`Microsoft.VisualStudio.Workload.VCTools`). Las
  Build Tools que ya estaban instaladas se dejan como están; la etapa de
  rust registra un WARN cuando su versión no es la fijada (cambiarla
  requiere el Visual Studio Installer y admin). Para pasar a una versión
  nueva, toma el enlace de Build Tools de la tabla "Fixed-version
  Bootstrappers" del
  [historial de versiones de Visual Studio](https://learn.microsoft.com/es-es/visualstudio/releases/2026/release-history)
  (el segmento de 64 caracteres hex de la URL es el SHA-256 del archivo),
  agrégalo a `pins.psd1` y cambia `RUST__MSVC_VERSION`.
- **GNU**: el GCC de WinLibs fijado (`pins.psd1`, SHA-256 verificado) va a
  `<INSTALL_DIR>/winlibs/<version>` y le llega al crate `cc` (ring,
  rquickjs, ...) con `CC_x86_64_pc_windows_gnu`,
  `CXX_x86_64_pc_windows_gnu` y `AR_x86_64_pc_windows_gnu`. No se agrega al
  PATH, y las compilaciones MSVC nunca leen esas variables.
- Pasar de GNU a MSVC desinstala el toolchain GNU (solo se conserva uno);
  el WinLibs extraído queda hasta que lo borres.

## Licencia de las Build Tools

Las Build Tools siguen la licencia de Visual Studio, no una licencia
gratuita aparte. Resumen (lee la licencia antes de basarte en esto): un
desarrollador individual, el trabajo open source, el aprendizaje en clase y
la investigación académica pueden usarla con una licencia nivel Community;
una organización "enterprise" (más de 250 PC o usuarios, o más de 1 millón
de USD de ingresos anuales) necesita una suscripción paga de Visual Studio
para el resto del trabajo. Lo que compilas es tuyo: la licencia cubre las
herramientas, no tu resultado (solo los archivos de runtime de Microsoft
que redistribuyes, como vcruntime, tienen condiciones). Si no está claro
para tu empleador, usa `RUST__BUILD_TOOLS=gnu`.

## Comandos

| Comando                          | Acción                                                   |
| -------------------------------- | -------------------------------------------------------- |
| `pwsh ./main.ps1 -Tool rust`     | Instala/actualiza el toolchain fijado y las herramientas |
| `rustup show`                    | Toolchain activo y targets instalados                    |
| `rustup target list --installed` | Targets del toolchain activo                             |
| `mise ls rust`                   | Versiones de Rust que maneja mise                        |
