# development-environment

[English](README.md) · **Español**

Repo de dotfiles + bootstrap. Dos pasos preparan una máquina nueva con
Windows 11 o Ubuntu/Linux con las herramientas de abajo (todas, o solo las
que elijas), sin necesitar una cuenta de administrador/root en ningún lugar
donde técnicamente se pueda evitar.

**PowerShell puro, sin herramienta de orquestación externa.** Todos los
scripts de este repo (pasado el primer paso de prerrequisitos) son
PowerShell 7 (`pwsh`) y se ejecutan sin cambios en Windows y en Linux.
`main.ps1` *es* el orquestador: llama directamente al `install.ps1` de cada
herramienta, en un orden fijo y explícito, sin ninguna herramienta externa
de resolución de dependencias. (Antes este repo usaba
[rotz](https://volllly.github.io/rotz) para eso; se eliminó; ver "Por qué no
hay herramienta de orquestación externa" más abajo.)

## Qué se instala

| Herramienta                               | Cómo                                                                                                                                                                                                                                                                                                                                                                                                                                                            | Windows                                                       | Linux                                |
| ----------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------- | ------------------------------------ |
| `git`                                     | descarga portable, sin admin                                                                                                                                                                                                                                                                                                                                                                                                                                    | `PortableGit-*-64-bit.7z.exe` de git-for-windows              | `apt` (sudo) o manual si no hay sudo |
| `mise`                                    | zip portable / instalador oficial                                                                                                                                                                                                                                                                                                                                                                                                                               | `mise-*-windows-x64.zip`                                      | `curl https://mise.run \| sh`        |
| `fonts`                                   | JetBrainsMono Nerd Font de las releases de `ryanoasis/nerd-fonts`, **por usuario** (sin admin): necesaria para los iconos de Neovim/LazyVim; se pone como fuente por defecto en Windows Terminal                                                                                                                                                                                                                                                                | `%LOCALAPPDATA%\Microsoft\Windows\Fonts` + registro en `HKCU` | `~/.local/share/fonts` + `fc-cache`  |
| `atac`                                    | `mise use --global github:Julien-cpsn/ATAC` (el backend genérico de releases de GitHub de mise, no necesita entrada en el registro)                                                                                                                                                                                                                                                                                                                             | vía mise                                                      | vía mise                             |
| `gh` (GitHub CLI)                         | `mise use --global aqua:cli/cli` (verifica checksum y attestation de GitHub)                                                                                                                                                                                                                                                                                                                                                                                    | vía mise                                                      | vía mise                             |
| `python`, `zig`                           | `mise use --global <tool>`                                                                                                                                                                                                                                                                                                                                                                                                                                      | vía mise                                                      | vía mise                             |
| `rust`                                    | `mise use --global rust@<RUST__VERSION>` (versión exacta fija; solo se conserva ese toolchain); herramientas de compilación en Windows según `RUST__BUILD_TOOLS`: MSVC (instaladas con UAC si eres administrador) o GNU + GCC de WinLibs fijado - [`rust/README.es.md`](rust/README.es.md)                                                                                                                                                                      | vía mise                                                      | vía mise                             |
| `java`                                    | `mise install` de las versiones mayores de Eclipse Temurin listadas en `JAVA__VERSIONS` (por defecto 8, 25) en paralelo, o `mise link` de un JDK que ya tengas (`JAVA__LOCAL_PATHS`); `JAVA__DEFAULT` queda como default de `mise use --global` y como variable de usuario `JAVA_HOME`; conserva 2 parches por versión mayor; desinstala los JDK eliminados/reemplazados; importa `~/.config/java/certs` en cada JDK - [`java/README.es.md`](java/README.es.md) | vía mise                                                      | vía mise                             |
| `maven`                                   | `mise use --global aqua:apache/maven@<pin>` (conserva solo la fijada), o `mise link` de un Maven existente (`MAVEN__LOCAL_PATH`) - [`maven/README.es.md`](maven/README.es.md)                                                                                                                                                                                                                                                                                   | vía mise                                                      | vía mise                             |
| `fzf`                                     | `mise use --global aqua:junegunn/fzf` (buscador difuso; lo usan `g z` de yazi y la paleta de tmux) - [`fzf/README.es.md`](fzf/README.es.md)                                                                                                                                                                                                                                                                                                                     | vía mise                                                      | vía mise                             |
| `zoxide`                                  | `mise use --global aqua:ajeetdsouza/zoxide` (saltos a directorios recientes: yazi, y `z`/`zi` con nav en Windows) - [`zoxide/README.es.md`](zoxide/README.es.md)                                                                                                                                                                                                                                                                                                | vía mise                                                      | vía mise                             |
| `yazi`                                    | `mise use --global aqua:sxyazi/yazi` + config + wrapper de shell `y` (ver abajo)                                                                                                                                                                                                                                                                                                                                                                                | vía mise                                                      | vía mise                             |
| `nav`                                     | Navegador de carpetas `t` (fzf: subcarpetas + carpetas recientes), `z`/`zi`, historial de carpetas recientes, alias y prompt de cmd, `pw5`/`pw7`; scripts en `~/.local/bin` + un bloque en `$PROFILE` - [`nav/README.es.md`](nav/README.es.md)                                                                                                                                                                                                                  | scripts copiados                                              | n/a (no hace nada)                   |
| `lazygit`                                 | `mise use --global aqua:jesseduffield/lazygit` (lo usa `<leader>gg` de LazyVim)                                                                                                                                                                                                                                                                                                                                                                                 | vía mise                                                      | vía mise                             |
| `lazysql`                                 | `mise use --global aqua:jorgerojas26/lazysql` (cliente SQL de terminal) - [`lazysql/README.es.md`](lazysql/README.es.md)                                                                                                                                                                                                                                                                                                                                        | vía mise                                                      | vía mise                             |
| `tmux`                                    | `mise use --global aqua:tmux/tmux-builds` + config. **Solo Linux**: no hay build nativo para Windows; ahí lo cubren los paneles y pestañas de Windows Terminal                                                                                                                                                                                                                                                                                                  | n/a (no hace nada)                                            | vía mise                             |
| `tree-sitter`                             | `mise use --global aqua:tree-sitter/tree-sitter`; nvim-treesitter compila los parsers con él - [`tree-sitter/README.es.md`](tree-sitter/README.es.md)                                                                                                                                                                                                                                                                                                           | vía mise                                                      | vía mise                             |
| `node`                                    | `mise use --global node@<NODE__VERSION>` (versión exacta, si no la LTS más nueva fijada como esa versión; se desinstala cualquier otro Node; Mason instala `markdownlint-cli2`, `pyright`, `markdown-toc` con npm)                                                                                                                                                                                                                                              | vía mise                                                      | vía mise                             |
| `ripgrep`                                 | `mise use --global aqua:BurntSushi/ripgrep` (`rg`, los pickers de grep de Neovim y grug-far)                                                                                                                                                                                                                                                                                                                                                                    | vía mise                                                      | vía mise                             |
| `fd`                                      | `mise use --global aqua:sharkdp/fd` (los pickers de archivos de Neovim)                                                                                                                                                                                                                                                                                                                                                                                         | vía mise                                                      | vía mise                             |
| `rumdl`                                   | `mise use --global aqua:rvben/rumdl` (alinea tablas markdown: `<leader>cT` en Neovim, `rumdl fmt` en este repo)                                                                                                                                                                                                                                                                                                                                                 | vía mise                                                      | vía mise                             |
| `jq`                                      | `mise use --global aqua:jqlang/jq` (procesador de JSON: `jq .clave archivo.json`; los hooks de Claude Code leen su entrada JSON con él)                                                                                                                                                                                                                                                                                                                         | vía mise                                                      | vía mise                             |
| `bat`                                     | `mise use --global aqua:sharkdp/bat` (`cat` con resaltado de sintaxis y números de línea: `bat archivo.ps1`)                                                                                                                                                                                                                                                                                                                                                    | vía mise                                                      | vía mise                             |
| `eza`                                     | `mise use --global aqua:eza-community/eza` (`ls` con íconos y estado de git: `eza -la --git`)                                                                                                                                                                                                                                                                                                                                                                   | vía mise                                                      | vía mise                             |
| `sd`                                      | `mise use --global aqua:chmln/sd` (buscar y reemplazar con sintaxis regex simple: `sd 'viejo' 'nuevo' archivo`)                                                                                                                                                                                                                                                                                                                                                 | vía mise                                                      | vía mise                             |
| `d2`                                      | `mise use --global aqua:d2lang/d2` (lenguaje de diagramas D2: `d2 archivo.d2 archivo.svg`; las docs de este repo dibujan sus diagramas con él)                                                                                                                                                                                                                                                                                                                  | vía mise                                                      | vía mise                             |
| `neovim` + `LazyVim`                      | `mise use --global aqua:neovim/neovim` + clonar/actualizar [LazyVim/starter](https://github.com/LazyVim/starter) (ver abajo)                                                                                                                                                                                                                                                                                                                                    | vía mise                                                      | vía mise                             |
| `azure-cli`                               | `mise use --global github:Azure/azure-cli` (release portable, Python incluido) - guía de login/proxy/certificados en [`azure-cli/README.es.md`](azure-cli/README.es.md)                                                                                                                                                                                                                                                                                         | vía mise                                                      | vía mise                             |
| `kubectl`                                 | `mise use --global aqua:kubernetes/kubernetes/kubectl` + `aqua:Azure/kubelogin` (login de AKS con Entra ID) - [`kubectl/README.es.md`](kubectl/README.es.md)                                                                                                                                                                                                                                                                                                    | vía mise                                                      | vía mise                             |
| `mcp-inspector` (desactivada por defecto) | `mise use --global npm:@modelcontextprotocol/inspector` (probar servidores MCP: `mcp-inspector`; necesita Node)                                                                                                                                                                                                                                                                                                                                                 | vía mise                                                      | vía mise                             |
| `rscode` (desactivada por defecto)        | `mise use --global github:rokartur/rscode` (VS Code portado a Rust/GPUI; actualizar/reinstalar/eliminar en [`rscode/README.es.md`](rscode/README.es.md))                                                                                                                                                                                                                                                                                                        | vía mise                                                      | vía mise                             |
| `vscode`                                  | Se instala solo si falta (instalador por usuario en Windows, `.tar.gz` en Linux) + perfiles `Lite` / `NoAI-NoGit` + Workspace Trust apagado - [`vscode/README.es.md`](vscode/README.es.md)                                                                                                                                                                                                                                                                      | `%LOCALAPPDATA%\Programs\Microsoft VS Code`                   | `INSTALL_DIR/vscode`                 |
| `winc`                                    | `mise use --global github:DEEIX-AI/Winc`, solo Windows (editor nativo en Rust; se elimina la carpeta portable `data` para que la configuración viva en `%APPDATA%\winc`; búsqueda de actualizaciones apagada) - [`winc/README.es.md`](winc/README.es.md)                                                                                                                                                                                                        | vía mise                                                      | -                                    |
| `toolbox` (desactivada por defecto)       | JetBrains Toolbox App, solo Windows, se instala solo si falta (instalador por usuario verificado con SHA-256) + estadísticas anónimas apagadas - [`toolbox/README.es.md`](toolbox/README.es.md)                                                                                                                                                                                                                                                                 | `%LOCALAPPDATA%\JetBrains\Toolbox`                            | -                                    |

**Qué herramientas se instalan** lo decide, por herramienta, `<TOOL>__INSTALL=true|false`
(todas menos `mise` y `git`, que todo lo demás necesita), en
`defaults.properties` y sobrescribible por máquina en `application.properties`.
`-All`, la `I` del dashboard y `-Verify` cubren solo las que están en `true`.
Las que están en `false` (por defecto `mcp-inspector`, `rscode` y, en Windows, `toolbox`) aparecen bajo un encabezado aparte,
"Other installs" (se eligen por número), y en su propia sección de `-List`;
`-Tool azure-cli,kubectl` las instala igual (con un WARN). Para dejar fuera una
herramienta en una máquina, p. ej. `LAZYSQL__INSTALL=false`; para incluir una,
p. ej. `KUBECTL__INSTALL=true`. Si una herramienta en `true` necesita (`Needs`)
una en `false` que tampoco está en el PATH, `main.ps1` se detiene antes de
instalar nada y nombra las dos.

`git` **no** está en el registro de herramientas de mise (verificado contra
`github.com/jdx/mise/registry/*.toml`), así que se descarga directamente de
sus GitHub Releases como archivo autoextraíble portable (apt en Linux): sin depender de winget/scoop/apt, sin
admin.

El propio PowerShell 7 lo instala el paso de prerrequisitos de abajo, antes
que cualquier otra cosa de esta tabla.

## Preparar una máquina nueva

Dos pasos: **(1) prereq** instala PowerShell 7, **(2) `main.ps1`** instala
las herramientas que elijas.

```powershell
# Windows 11, desde un PowerShell normal (sin admin)
git clone <url-de-este-repo> $env:USERPROFILE\development-environment  # o copia la carpeta
cd $env:USERPROFILE\development-environment
powershell -ExecutionPolicy Bypass -File .\prereq.ps1
```

```bash
# Ubuntu/Linux
git clone <url-de-este-repo> ~/development-environment  # o copia la carpeta
cd ~/development-environment
bash prereq.sh
```

`prereq.ps1` primero quita la marca de "descargado de internet"
(`Zone.Identifier`, Mark of the Web) de cada `.ps1` del repo (si el repo se
copió como zip, la política `RemoteSigned` que configura los rechazaría) y
registra en el log cuántos archivos desbloqueó. Después pide tu
configuración (ver abajo). Si aun así algún script es rechazado, ejecútalo
saltándote la política: `pwsh -ExecutionPolicy Bypass -File .\main.ps1`.

Si Windows sigue rechazando un script por "not digitally signed" (por
ejemplo, porque el repo se copió como zip y ejecutas un script antes de
`prereq.ps1`), desbloquea a mano todos los archivos del repo, sin necesidad
de admin; cambia la ruta por donde esté tu copia:

```powershell
Get-ChildItem -Path "$env:USERPROFILE\development-environment" -Recurse -File |
    Unblock-File
```

Después abre una **terminal nueva** (para que tome el PATH actualizado) y,
desde la raíz del repo:

```
pwsh ./main.ps1                  # dashboard: configuración + estado, después una acción
pwsh ./main.ps1 -All             # todo, sin interacción
pwsh ./main.ps1 -Verify          # estado de cada herramienta; código de salida 1 si falta una
pwsh ./main.ps1 -Tool fd -Reinstall   # mise la vuelve a descargar y después corre la etapa
pwsh ./main.ps1 -Outdated        # versiones fijadas (<TOOL>__VERSION) que tienen una versión más nueva
pwsh ./main.ps1 -Tool lazysql    # una herramienta (se agregan sus dependencias si faltan)
pwsh ./main.ps1 -Tool neovim,fonts   # varias herramientas (separadas por comas)
pwsh ./main.ps1 -List            # muestra las herramientas y sale
pwsh ./main.ps1 -Tool azure-cli,kubectl   # herramientas con <TOOL>__INSTALL=false: se instalan al nombrarlas
```

El dashboard muestra primero la configuración que aplica esta ejecución
(cada clave de `defaults.properties` con tus valores propios, marcada
`default` u `override`) y después cada herramienta con un número, su estado
y su versión instalada:

| Estado    | Significado                                                                                                                          |
| --------- | ------------------------------------------------------------------------------------------------------------------------------------ |
| `OK`      | Instalada (mise la tiene y su comando está en el PATH)                                                                               |
| `MISSING` | No está en la config global de mise, no está instalada o su comando no está en el PATH                                               |
| `DRIFT`   | Instalada, pero no en la versión fijada en `<TOOL>__VERSION` (git y mise: listada en `pins.psd1`): la próxima instalación lo corrige |
| `N/A`     | No hay nada que verificar (fuentes, etapas que solo escriben configuración)                                                          |
| `SKIP`    | Es para el otro SO                                                                                                                   |

Una línea `-> <command> resolves to ..., not mise's` debajo de una
herramienta significa que otra copia (winget, scoop, una instalación manual)
aparece antes en el PATH. Después elige una acción:

| Entrada     | Acción                                                                                               |
| ----------- | ---------------------------------------------------------------------------------------------------- |
| `I` (o `A`) | Instala/actualiza todas las herramientas con `<TOOL>__INSTALL=true` (no las "Other installs")        |
| `3,5 7`     | Instala esas herramientas                                                                            |
| `R`         | Reinstalar: pregunta cuáles (`I` o números); mise las vuelve a descargar y después corren sus etapas |
| `V`         | Verificar: vuelve a mostrar los estados y sale (código 1 si alguna está `MISSING`)                   |
| `Q`         | Salir                                                                                                |

Una entrada inválida simplemente vuelve a preguntar. Sin terminal (CI,
entrada por tubería) el dashboard se niega a ejecutarse y te indica usar
`-All`, `-Tool` o `-Verify`. Reinstalar fuerza `mise install --force` para
las versiones que mise ya tiene; una herramienta que mise no maneja solo
vuelve a correr su etapa (todas las etapas son idempotentes).

Como puede que git aún no exista en una máquina nueva, también puedes
copiar esta carpeta a la máquina nueva (USB, `scp`, sincronización en la
nube, etc.) y ejecutar el script de prerrequisitos desde ahí: `main.ps1`
instala git por ti (ver "Qué se ejecuta realmente, y en qué orden" más
abajo).

### Configuración: `defaults.properties` + `application.properties`

Dónde quedan las descargas/instalaciones/respaldos, tu identidad de git,
las versiones mayores de Java y las versiones fijadas de herramientas
vienen de dos archivos en la raíz del repo, leídos como capas:

- **`defaults.properties`** (versionado): todas las claves, su valor por
  defecto y su documentación; igual en todas las máquinas (Java 8 y 25,
  las versiones fijadas de Rust y Node, rutas relativas a tu carpeta de
  usuario).
- **`application.properties`** (por máquina, en el gitignore, contiene
  datos personales): solo tu identidad de git y las claves que sobrescribes
  en esta máquina. Una clave presente acá gana, **incluso con valor vacío**
  (p. ej. `RUST__VERSION=` = el stable más nuevo en esta máquina); borra la
  línea para volver al valor por defecto. Las claves del otro SO y las
  desconocidas se ignoran.
- **`application-sample.properties`** (versionado): todas las claves,
  incluidas las opcionales, agrupadas por herramienta y comentadas. Copia a
  `application.properties` solo las líneas que quieras sobrescribir: copiar
  el archivo entero sin comentar congelaría todos los valores por defecto en
  esa máquina. `main.ps1` avisa cuando sus claves y las de
  `defaults.properties` no coinciden.

Cada clave se llama `<TOOL>__<SETTING>`: la herramienta del catálogo que
configura (en mayúsculas, `-` como `_`), dos guiones bajos y luego el
ajuste (`GIT__EMAIL`, `MAVEN__LOCAL_PATH`, `FD__VERSION`), y ambos archivos
agrupan las claves por herramienta en orden de instalación. Dos prefijos no
son herramientas: `WINDOWS__`/`LINUX__` (carpetas, cada uno se lee solo en
su SO) y `FOLDER__SHORTCUTS` (compartida por yazi y nav).

**`prereq.ps1` / `prereq.sh` lo configuran de forma interactiva:**

- Primero se pregunta cualquier clave cuyo valor efectivo falte, esté vacío
  o sea inválido; en una máquina nueva normalmente son solo
  `GIT__NAME`/`GIT__EMAIL` (valor por defecto entre corchetes:
  `git config --global` si git existe; Enter lo acepta).
- Después se muestra cada valor efectivo, marcado `default` u `override`,
  con `Use these settings? [Y/n/e]`: `Y`/Enter continúa, `n` cancela
  limpiamente (nada instalado, archivo sin tocar), `e` vuelve a preguntar
  todos los valores con los actuales como defaults.
- Al guardar se reescribe `application.properties` con solo la identidad de
  git y los valores que difieren de `defaults.properties`: un valor igual al
  defecto se elimina, y también las claves del otro SO y las desconocidas
  (los scripts lo avisan antes). Un archivo completo antiguo se normaliza
  así al responder `Y`.
- **Validación** (valores efectivos): las rutas son relativas a tu carpeta
  de usuario o absolutas *para este SO* (la forma del otro SO se rechaza y
  se vuelve a preguntar), y tienen que poder crearse y escribirse (sin
  admin/sudo; se escribe/borra un archivo temporal para verificarlo).
  `GIT__NAME` no puede estar vacío y `GIT__EMAIL` debe contener `@`.
  `GIT__SSL_VERIFY` debe ser `true` o `false` (en cualquier combinación de
  mayúsculas, se guarda en minúsculas; responder `false` muestra una
  advertencia de man-in-the-middle). `JAVA__VERSIONS` es una lista de
  enteros positivos separados por comas y `JAVA__DEFAULT` debe ser uno de
  ellos. Solo las claves opcionales (`JAVA__LOCAL_PATHS`,
  `MAVEN__LOCAL_PATH`, `RUST__VERSION`, `RUST__TARGETS`, `RUST__BUILD_TOOLS`,
  `NODE__VERSION`, `FOLDER__SHORTCUTS`) y las versiones `<TOOL>__VERSION`
  pueden estar vacías.
- **Sin interacción** (sin terminal, entrada por tubería, CI): sin
  preguntas. Un archivo ausente se crea con la identidad de git vacía y el
  script **falla** listando las claves que siguen vacías, así que una
  primera ejecución sin interacción falla a propósito; completa
  `application.properties` y vuelve a ejecutar. Un archivo existente no se
  toca (con una advertencia si tiene claves del otro SO).
- `main.ps1` se niega a ejecutarse hasta que la configuración efectiva esté
  completa (así un archivo editado a mano no se salta las verificaciones);
  ahí las claves del otro SO solo producen una advertencia.

**Las versiones de las herramientas también están fijadas.** Cada
herramienta que instala mise tiene una clave `<TOOL>__VERSION` en
`defaults.properties` (`FD__VERSION=10.5.2`; la segunda descarga de una
herramienta agrega su nombre: `KUBECTL__KUBELOGIN_VERSION=0.2.23`),
así que todas las máquinas instalan las mismas versiones
probadas (`mise use --global fd@10.5.2`). Sobrescribe una por máquina en
`application.properties`; un valor vacío significa "la última al momento
de instalar". Cada spec indica su backend (`aqua:sharkdp/fd`, no `fd`),
así un cambio en el registro de mise nunca mueve una herramienta a otro
backend: los nombres cortos `neovim` y `eza` apuntan a plugins vfox
(código Lua, sin checksum). Solo las herramientas propias de mise
(python, zig, java, node, rust) conservan su nombre corto. El campo
`Replaces` de una entrada del catálogo mueve una instalación hecha con el
nombre corto viejo a la clave nueva la próxima vez que corre su etapa. `RUST__VERSION` y `NODE__VERSION` (también un
x.y.z exacto) siguen sus propias reglas, y Java usa `JAVA__VERSIONS`.
`pwsh ./main.ps1 -Outdated` lista las versiones fijadas que tienen una
versión más nueva (solo lectura); `-Verify` reporta como `DRIFT` una
herramienta instalada en otra versión. Las herramientas que instalas tú con
`mise use -g` no se tocan.

**Las descargas fuera de mise están fijadas por SHA-256.** Su versión
también es una clave (`GIT__VERSION`, `MISE__VERSION`, `FONTS__VERSION`,
`RUST__WINLIBS_VERSION`, `RUST__MSVC_VERSION`), y `pins.psd1` lista, por
versión, la URL y el SHA-256 de PortableGit, de mise, de la fuente
JetBrainsMono Nerd Font, de WinLibs GCC y del bootstrapper de Visual Studio
Build Tools. Una versión que no está ahí hace fallar `main.ps1` antes de
ejecutar nada (salvo mise: `mise self-update` verifica él mismo la firma de
la release), y un valor vacío significa la versión más nueva listada ahí. Un archivo cuyo hash no
coincide se borra y no se extrae nada. Un mise ya instalado pasa a la
versión fijada con `mise self-update <version>` (verifica la firma de la
release), nunca a "la última", y una PortableGit en `INSTALL_DIR\git` en
otra versión se reemplaza por la fijada (se extrae al lado y luego se
intercambia, así que una descarga fallida no toca el git que funciona). Un
git instalado de otra forma (el instalador de Git for Windows) nunca se
reemplaza. `-Verify` y el dashboard muestran `DRIFT` cuando `git` o `mise`
reportan otra versión que la fijada. Para subir una, toma el digest `sha256` del
nuevo archivo en su página de release de GitHub, agrega la versión con su
Url y Sha256 a `pins.psd1` y cambia la clave en `defaults.properties`. Dos descargas quedan sin fijar a propósito, porque se
actualizan solas: JetBrains Toolbox (verificado contra el SHA-256 que
publica JetBrains) y VS Code.

Ver "Dónde quedan descargas e instalaciones, y tu identidad de git" más
abajo.

Cada línea impresa sigue el mismo formato:
```
[yyyy-MM-dd HH:mm:ss.fff] [LEVEL] [tag] message
```
La marca de tiempo con milisegundos es lo importante: si una ejecución se
cuelga o falla, mira la última línea impresa y el tiempo transcurrido desde
la anterior; eso te dice exactamente qué etapa se estaba ejecutando y
cuánto tiempo llevaba. Ver "Formato estándar de log" más abajo para la
historia completa, incluido `Invoke-Stage`, que es lo que realmente produce
las líneas de inicio/fin/tiempo transcurrido de cada etapa.

### Qué se ejecuta realmente, y en qué orden

1. **`prereq.ps1`** (Windows, con el PowerShell 5.1 que trae Windows: no se
   garantiza que exista nada más todavía) o **`prereq.sh`** (Linux, con bash
   normal). Su único trabajo: instalar PowerShell 7 (`pwsh`) de forma
   portable, sin admin/sudo, en la versión LTS fijada en `PWSH__VERSION`
   (pins.psd1 `PwshWindows`/`PwshLinux`, con SHA-256 verificado) en
   `<INSTALL_DIR>/pwsh7`. Una copia ahí en otra versión se reemplaza; un pwsh
   instalado de otra forma (Microsoft Store, MSI, apt) se usa tal cual, con un
   WARN. También apaga la telemetría y el aviso de actualización de
   PowerShell antes de que pwsh arranque por primera vez, desbloquear los
   `.ps1` del repo (Windows) y pedir / confirmar `application.properties`
   (ver arriba). No instala ninguna herramienta y no pasa el control a nada:
   tú abres una terminal nueva y ejecutas `main.ps1`. Es la *única* pieza de
   lógica duplicada a propósito en el repo; ver "Por qué PowerShell 7 para
   todo" más abajo.
2. **`main.ps1`**, el *único* script a partir de aquí, en los dos SO. Las
   herramientas están en una tabla ordenada al principio del archivo; lo que
   selecciones se ejecuta en este orden canónico:
   1. Variables de entorno (siempre primero): `$env:DOTFILES` (persistida)
      y, solo en Windows, `XDG_CONFIG_HOME`/`XDG_DATA_HOME`/
      `XDG_CACHE_HOME`/`XDG_STATE_HOME`, para que las herramientas lean su
      config de `~/.config/<tool>` igual que hacen por defecto en Linux.
      También en Windows: `ssl-revoke-best-effort` en
      `%USERPROFILE%\.curlrc`, para que el `curl.exe` de Windows no falle con
      `CRYPT_E_NO_REVOCATION_CHECK` detrás de un proxy o de inspección SSL
      (el mismo arreglo que git recibe con `http.schannelCheckRevoke`). Un
      `.curlrc` existente se conserva; solo se agrega esa línea.
   2. **mise**: una dependencia *dura*: atac/gh/python/rust/zig/java/maven/
      fzf/zoxide/yazi/nav/tmux/lazygit/lazysql/tree-sitter/rumdl/jq/bat/eza/sd/d2/neovim la
      necesitan. Si esta etapa falla, toda la ejecución se aborta de inmediato
      en lugar de seguir con etapas que no pueden funcionar sin ella.
   3. **git**: también dura: neovim (y los plugins de tmux) necesitan `git`
      en el PATH para clonar/actualizar.
   4. **fonts, windows-terminal, atac, gh, python, rust, zig, java,
      maven, fzf, zoxide, yazi, nav, tmux, lazygit, lazysql, tree-sitter,
      node, ripgrep, fd, rumdl, jq, bat, eza, sd, d2, neovim**, en ese orden: etapas *blandas*: una falla
      aquí se registra y la ejecución continúa, porque ninguna bloquea a las
      demás. `windows-terminal` y `nav` no hacen nada en Linux y `tmux` no hace nada
      en Windows (no hay build nativo; ahí lo cubren los paneles y pestañas
      de Windows Terminal). `neovim` va al final porque necesita las dos herramientas
      duras de arriba.
   5. Un resumen final: el nombre de cada etapa con `OK`/`FAILED`, y el
      tiempo total.

   Con `-All` (o `I` en el dashboard) se ejecutan todas las herramientas. Con
   una selección, solo se ejecutan las seleccionadas, más **mise y/o git
   primero, como etapas duras, cuando la selección los necesita y todavía no
   están en el PATH** (`-Tool lazysql` en una máquina que ya tiene mise
   instala solo lazysql; en una máquina vacía instala mise y después
   lazysql). Si seleccionas `mise` o `git` tú mismo, siempre se ejecutan.

Abre una **terminal nueva** después, para que los cambios de PATH/variables
de entorno surtan efecto.
## Por qué no hay herramienta de orquestación externa

Este repo antes ejecutaba el comando de instalación de cada herramienta a
través de [rotz](https://volllly.github.io/rotz), un gestor de dotfiles, con
un `dot.yaml` en la carpeta de cada herramienta que describía sus
`installs:`/`links:`/`depends:`. Se eliminó:

- **`rotz link` no podía desplegar archivos de config de forma fiable
  aquí.** Confirmado leyendo el propio código de rotz (`src/config.rs`,
  `src/commands/link.rs`): sus dos únicos modos de enlace son `Symbolic`
  (necesita el Modo de desarrollador de Windows, que a su vez necesita una
  sesión de admin para activarse; se reprodujo la falla real: `rotz link`
  devolviendo "A required privilege is not held by the client (os error
  1314)") y `Hard` (los enlaces duros de archivos fallan directamente en
  cuanto el repo de dotfiles y `$HOME` están en unidades distintas, p. ej.
  `D:\...\development-environment` frente a `C:\Users\...`: una
  configuración normal, no un caso raro). Ninguno está garantizado, así que
  ahora los dotfiles se despliegan **copiándolos**; ver "Despliegue de
  dotfiles" más abajo.
- Una vez que `link` había que reemplazarlo, `install` era lo único que
  seguía haciendo rotz, y eso es solo "ejecutar un comando por herramienta,
  en orden de dependencias": fácil de hacer directamente en `main.ps1` con
  un orden explícito y fijo (ver "Qué se ejecuta realmente, y en qué orden"
  arriba) en lugar de un resolvedor genérico basado en `depends:`. Una pieza
  móvil menos, una cosa menos que instalar antes de que puedan empezar a
  instalarse las herramientas de verdad.

## Por qué PowerShell 7 para todo

Este repo antes tenía un `install.ps1` **y** un `install.sh` por
herramienta. Eso significaba escribir cada arreglo dos veces, en dos
dialectos de shell con reglas distintas de manejo de errores y de comillas:
fácil que los dos se desincronizaran sin que nadie lo notara (que es
justamente lo que pasó, y parte de por qué este repo se sigue
simplificando).

PowerShell 7 (`pwsh`) se ejecuta de forma nativa tanto en Linux como en
Windows, y este repo ya lo instala como una de sus herramientas. Así que, en
lugar de introducir un lenguaje nuevo (p. ej. Python) para unificar, cada
`install.ps1` de este repo es un único script de pwsh7 con ramas
`$IsWindows`/`$IsLinux` solo donde el SO realmente difiere (el registro de
Windows frente a `~/.profile` para persistir PATH/variables de entorno,
`apt` frente a un zip portable para una herramienta concreta, etc.): un
archivo, un único lugar donde arreglar las cosas, en lugar de dos.

El único lugar donde esto no aplica del todo es el paso de prerrequisitos
(`prereq.ps1` / `prereq.sh`): pwsh7 lo tiene que instalar *algo*, y ese algo
no puede ser un script de pwsh7, así que es un bloque pequeño, duplicado a
propósito y autocontenido de "descargar y extraer pwsh7" (con su propia
copia mínima de la función de log estándar) en PowerShell 5.1 nativo
(Windows) y bash (Linux). Todo lo que viene después vive en un único lugar.

## Formato estándar de log

Todos los scripts de este repo registran igual:
```
[yyyy-MM-dd HH:mm:ss.fff] [LEVEL] [tag] message
```
- **Marca de tiempo**, con resolución de milisegundos: permite calcular
  exactamente cuánto duró cualquier hueco entre dos líneas, que es la
  herramienta principal para encontrar a posteriori un cuelgue o un paso
  lento.
- **LEVEL**: `INFO`/`WARN`/`ERROR`, con ancho fijo para que las líneas
  queden alineadas.
- **tag**: qué script/etapa produjo la línea (`bootstrap`, `mise`, `git`,
  `external`, ...).

`Write-Log` (`lib/common.ps1`) es la función que hay detrás de esto en todos
los scripts de pwsh7. Además, `main.ps1` envuelve cada etapa en
`Invoke-Stage`, que registra una línea de inicio, una de fin con el tiempo
transcurrido y, si falla, una línea `ERROR` también con el tiempo
transcurrido, así siempre sabes qué etapa se estaba ejecutando y cuánto
llevaba. `Invoke-ExternalCommand` (también en `common.ps1`) hace lo mismo
con una llamada a un programa externo real (mise, git, apt-get, ...),
encerrando su salida sin modificar entre líneas de log `STARTING`/`FINISHED`
para que no haya duda de qué salida es del propio repo y cuál del programa.

`prereq.ps1` y `prereq.sh` tienen cada uno su propia copia mínima de esta
misma función de log (ver "Por qué PowerShell 7 para todo" arriba para saber
por qué no pueden compartir `common.ps1`), así que el formato es coherente
desde la primera línea que imprime el bootstrap.

## Dónde quedan descargas e instalaciones, y tu identidad de git (`application.properties`)

Se configura en un único lugar en lugar de fijarlo en el código de cada
herramienta: el `defaults.properties` versionado en la raíz del repo, con
tus valores por máquina de `application.properties` encima (en el
gitignore, escrito por `prereq.ps1`/`prereq.sh` a partir de tus respuestas;
ver "Configuración" arriba). Líneas `KEY=value` simples con comentarios `#`;
las claves usan un doble guion bajo como separador de sección. Los valores
por defecto son así:

```
WINDOWS__DOWNLOADS_DIR=.local/downloads   # where downloaded archives are saved
WINDOWS__INSTALL_DIR=.local/opt           # where they get extracted to, one folder per tool
WINDOWS__BACKUP_DIR=.local/backup         # where replaced config files are moved to
LINUX__DOWNLOADS_DIR=.local/downloads
LINUX__INSTALL_DIR=.local/opt
LINUX__BACKUP_DIR=.local/backup
GIT__NAME=                                # git identity, used on both OSes
GIT__EMAIL=
GIT__SSL_VERIFY=true                      # false = git does NOT verify TLS certificates (insecure, see below)
JAVA__VERSIONS=8,25                          # Temurin majors java/install.ps1 installs, both OSes
JAVA__DEFAULT=25                              # system default (java/javac, JAVA_HOME); must be in the list
JAVA__LOCAL_PATHS=                            # OPTIONAL, may be empty: existing JDK homes, ";"-separated
MAVEN__LOCAL_PATH=                            # OPTIONAL, may be empty: an existing Maven home
RUST__VERSION=1.101.0                         # OPTIONAL, may be empty (= newest stable): exact Rust version, the only toolchain kept
RUST__TARGETS=                                # OPTIONAL, may be empty: extra rustup targets, comma-separated (e.g. aarch64-linux-android)
RUST__BUILD_TOOLS=auto                        # OPTIONAL (empty = auto): Windows build tools for Rust, auto|msvc|gnu (see rust/README.md)
NODE__VERSION=26.15.1                         # OPTIONAL, may be empty (= newest LTS): exact Node version, the only one kept
FOLDER__SHORTCUTS=                            # OPTIONAL, may be empty: up to 9 folders for yazi's g 1..g 9 and nav's t, ";"-separated
LAZYSQL__INSTALL=true                         # one per tool but mise/git: false = not in -All / I / -Verify (see above)
```

Cada SO lee solo su propia sección (`WINDOWS__*` en Windows, `LINUX__*` en
Linux; `GIT__*`, `JAVA__*`, `MAVEN__*`, `RUST__*`, `NODE__*`, y `FOLDER__*` en los dos). Cada valor de
directorio puede ser **relativo** (se une con `$HOME`/`%USERPROFILE%`, como
arriba) o una **ruta absoluta**, p. ej.:

```
WINDOWS__DOWNLOADS_DIR=D:\tools\download
LINUX__DOWNLOADS_DIR=/opt/tools/download
```

Las rutas de Windows y de Linux nunca son intercambiables: un valor absoluto
de `WINDOWS__` debe tener forma de Windows (letra de unidad o UNC) y un
valor de `LINUX__` no debe tener letra de unidad. Un valor con la forma
equivocada, o una clave ausente/vacía para el SO en uso, hace que todos los
scripts que leen estos valores (`Get-BootstrapPaths` en `lib/common.ps1`, y
`prereq.ps1`/`prereq.sh` a mano) fallen de inmediato con un mensaje claro que
nombra la clave, en lugar de destrozar la ruta en silencio.

**Identidad de git.** El `git/gitconfig` versionado no tiene sección
`[user]`; incluye `~/.gitconfig.local` en su lugar. `git/install.ps1`
escribe ahí `GIT__NAME`/`GIT__EMAIL` (solo cuando difieren, sin tocar nunca
otras claves de ese archivo y sin escribir nunca valores vacíos). Los dos
son obligatorios (prereq los pide y `main.ps1` se niega a ejecutarse si
están vacíos); para cambiarlos después, edita `application.properties` (o
vuelve a ejecutar prereq y elige `e`) y ejecuta de nuevo
`pwsh ./main.ps1 -Tool git`.

**Verificación TLS de git.** `GIT__SSL_VERIFY` (`true`/`false`, obligatorio)
controla `http.sslVerify` en `~/.gitconfig.local`. `false` DESACTIVA la
verificación de certificados para todos los remotos HTTPS (riesgo de
man-in-the-middle; se registra un WARN en cada ejecución de la etapa git);
`true` vuelve a quitar ese ajuste. Es preferible el almacén de certificados
del sistema, `http.sslCAInfo` o un ajuste por host; ver
`git/README.es.md`.

**Versiones de Java.** `JAVA__VERSIONS` (versiones mayores de Temurin
separadas por comas) y `JAVA__DEFAULT` (una de ellas) le dicen a
`java/install.ps1` qué instalar y qué JDK es el predeterminado; también
pone la variable de usuario `JAVA_HOME` apuntando al enlace
`temurin-<DEFAULT>` de mise. Las dos son obligatorias. Después de cambiarlas,
ejecuta de nuevo `pwsh ./main.ps1 -Tool java` (ver
[`java/README.es.md`](java/README.es.md)). Quitar una versión mayor de la
lista **desinstala** sus JDK Temurin en esa ejecución (nunca el
predeterminado; solo se tocan los nombres `temurin-*`/`local-*`).

**JDK / Maven locales (claves opcionales).** `JAVA__LOCAL_PATHS` (homes de
JDK separados por `;`; la versión mayor de cada uno debe estar en
`JAVA__VERSIONS`) y `MAVEN__LOCAL_PATH` (un home de Maven) te permiten usar
instalaciones que ya tienes: se enlazan en mise (`mise link`, una
junction/symlink; tu directorio nunca se modifica) en lugar de descargarse,
y la descarga de Temurin de una versión mayor cubierta se desinstala. Son
las **únicas claves que pueden estar vacías o ausentes** (todo lo demás es
obligatorio). `prereq` las pregunta (Enter = vacío = descargar; `-` borra un
valor existente) y rechaza rutas que no existen o que no tienen
`bin/java(.exe)` / `bin/mvn(.cmd)`. Detalles:
[`java/README.es.md`](java/README.es.md),
[`maven/README.es.md`](maven/README.es.md).

**Versiones de Rust y Node (claves opcionales).** `RUST__VERSION` fija una
versión exacta de Rust (`1.101.0`) y `NODE__VERSION` una versión exacta de
Node (`26.15.1`), así todas las computadoras usan las mismas.
`pwsh ./main.ps1 -Tool rust` instala ese toolchain, lo deja como
predeterminado de rustup y desinstala cualquier otro toolchain numerado (los
toolchains de canal como `stable`/`nightly` se conservan); `-Tool node`
instala esa versión de Node y desinstala cualquier otra. Vacío = la última
versión estable de Rust / la LTS más nueva de Node, cada una fijada como esa
versión exacta. En Windows la etapa de Rust usa el
toolchain GNU (`<version>-x86_64-pc-windows-gnu`, trae su propio linker)
salvo que estén instaladas las MSVC C++ Build Tools (se detectan con
`vswhere`): un toolchain `*-msvc` necesita el `link.exe` de Microsoft.
Instalar Visual Studio Build Tools (carga de trabajo C++) requiere admin, así
que queda como paso manual; después vuelve a ejecutar `-Tool rust` para
pasar a MSVC. `RUST__TARGETS` (separados por coma, por ejemplo
`aarch64-linux-android,x86_64-linux-android` para Android con `cargo ndk`) se
agregan al toolchain fijado con `rustup target add`, así una nueva
`RUST__VERSION` conserva los mismos targets. Los builds de Android funcionan
con el toolchain GNU: el clang del NDK enlaza el `.so`, y el toolchain del
host solo compila `build.rs` y las macros procedurales.

**Atajos de yazi (clave opcional).** `FOLDER__SHORTCUTS` es una tercera clave
que puede estar vacía o ausente: hasta 9 carpetas, separadas por `;`, cada
una una ruta absoluta para el SO o que empiece por `~` (tu carpeta de
usuario), p. ej. `~/projects;D:\work\my notes`. La etapa de yazi las
convierte en saltos `g 1` .. `g 9` (`Go to <nombre de carpeta>`). `prereq`
solo verifica la *forma* de cada ruta; una carpeta que no existe se omite
con un WARN cuando se ejecuta la etapa de yazi, y los números siguen siendo
consecutivos. En Windows, el navegador de carpetas `t` lista las mismas
carpetas. Después de cambiarla, ejecuta de nuevo
`pwsh ./main.ps1 -Tool yazi,nav`. Detalles:
[`yazi/README.es.md`](yazi/README.es.md), [`nav/README.es.md`](nav/README.es.md#carpetas-de-atajos).

En la práctica:

- **`DOWNLOADS_DIR`** acaba conteniendo el `.zip`/`.tar.gz`/`.exe`
  autoextraíble tal cual de cada herramienta portable (mise, git, el
  propio pwsh7), exactamente como se descargó de GitHub Releases. Los
  archivos de aquí **se conservan, no se borran** después de extraerlos:
  una nueva ejecución que encuentra ya el mismo nombre de archivo se salta
  la descarga por completo (los nombres de los assets de las releases de
  GitHub casi siempre incluyen la versión, así que es una caché útil, no
  solo una comodidad para depurar).
- **`INSTALL_DIR`** (el `INSTALL_DIR` del SO actual) acaba conteniendo una
  subcarpeta por herramienta: `<INSTALL_DIR>/git`,
  `<INSTALL_DIR>/mise`, `<INSTALL_DIR>/pwsh7`, cada una con el contenido
  completo extraído del archivo de esa herramienta. Cada script de
  instalación localiza su ejecutable dentro de su propia subcarpeta (y lo
  busca si el archivo anida carpetas) y agrega esa subcarpeta al PATH: no se
  copia nada a un directorio `bin` aparte.

Dos excepciones, ambas señaladas en los propios scripts: mise en Linux lo
instala el script instalador oficial de mise, que elige su propia ubicación
(`~/.local/bin/mise`); y los datos internos *propios* de mise (toolchains
instalados, shims) viven en `~/.local/share/mise/...`, la convención propia
de mise, sin relación con `INSTALL_DIR`.

**Rutas largas en Windows.** En Windows, `main.ps1` lee (nunca escribe)
`HKLM\SYSTEM\CurrentControlSet\Control\FileSystem\LongPathsEnabled` justo
después de la etapa de entorno y registra OK o un WARN. Git ya lo resuelve
con `core.longpaths` en `git/gitconfig`; activar las rutas largas para todo
el SO necesita admin, así que el repo nunca lo hace. Desde un PowerShell
elevado, ejecuta
`New-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\FileSystem' -Name LongPathsEnabled -Value 1 -PropertyType DWORD -Force`.

## El wrapper de shell `y` de yazi (`cd` rápido al salir)

`yazi/install.ps1` instala yazi con mise *y* agrega la
[función de shell `y` oficial](https://yazi-rs.github.io/docs/quick-start#shell-wrapper)
a tu perfil de shell: Windows: el `$PROFILE` de pwsh7; Linux: `~/.bashrc`.

Ejecutar `yazi` directamente solo afecta al propio proceso de yazi: navegues
al directorio que navegues, al salir tu shell vuelve siempre exactamente a
donde empezaste. La función `y` lo resuelve pasándole `--cwd-file` a yazi,
leyendo después en qué directorio estabas al salir y haciendo `cd` de tu
shell real hasta ahí; así `y` (en lugar de `yazi`) es la versión de
"navega por ahí y luego quédate de verdad ahí".

Se escribe de forma idempotente entre los marcadores
`# >>> yazi shell wrapper ... >>>` / `# <<< ... <<<`, y una nueva ejecución
reemplaza todo lo que hay entre ellos en lugar de agregar un duplicado. En
Windows va al perfil de todos los hosts de pwsh7
(`$PROFILE.CurrentUserAllHosts`, `Documents\PowerShell\profile.ps1`), así
que `y` también funciona en las terminales de VS Code e IntelliJ; un bloque
que versiones anteriores dejaron en el `$PROFILE` solo de consola se mueve
ahí. En Linux va a `~/.bashrc`. Abre una **terminal nueva** (o
`. $PROFILE.CurrentUserAllHosts` / `source ~/.bashrc`) antes de que `y`
esté disponible.

También activa el plugin zoxide de yazi (`zoxide` y `fzf` vienen de sus
propias etapas, que se ejecutan justo antes de `yazi`), así que `g z` / `Z`
dentro de yazi salta a directorios visitados recientemente. En Windows pone
`YAZI_CONFIG_HOME=~/.config/yazi`, porque si no yazi lee
`%APPDATA%\yazi\config`. Atajos de teclado y cómo verificar la
configuración: [`yazi/README.es.md`](yazi/README.es.md).

## Configurar GitHub CLI (`gh`): login e integración con git

Git siempre se autentica en GitHub a través de `gh`: el `git/gitconfig`
versionado pone `!gh auth git-credential` como credential helper para
`github.com` y `gist.github.com`. Son las mismas entradas que escribiría
`gh auth setup-git`, guardadas en el archivo versionado porque `Sync-DotLink`
vuelve a desplegar `~/.gitconfig` y se perdería todo lo que `setup-git`
hubiera agregado ahí. El único paso manual, una vez por máquina (flujo
interactivo con navegador/código de dispositivo):

```powershell
gh auth login -h github.com -p https -w
```

Comandos, verificaciones y solución de problemas (incluido el error de
Schannel de Windows `CRYPT_E_NO_REVOCATION_CHECK`):
[`gh/README.es.md`](gh/README.es.md).

## LazyVim: se clona una vez y se actualiza en cada ejecución

`neovim/install.ps1` clona [LazyVim/starter](https://github.com/LazyVim/starter)
en `~/.config/nvim` la primera vez, y **conserva su carpeta `.git`** (una
versión anterior de este repo la borraba justo después de clonar, lo que
significaba que solo se podía instalar una vez y nunca actualizar). En cada
ejecución posterior:

- Si existe `~/.config/nvim/.git`, ejecuta `git -C <path> pull --ff-only`
  para ponerlo al día con upstream.
- Si `~/.config/nvim` existe pero no tiene `.git` (un resto de una versión
  anterior de este repo), borra esa carpeta y vuelve a clonar desde cero:
  se repara solo, así que una máquina que ejecutó el comportamiento antiguo
  una vez gana automáticamente la capacidad de actualizarse en su siguiente
  ejecución.

Los ajustes propios de este repo (`neovim/config/lua/config`,
`neovim/config/lua/plugins`) se despliegan con `Sync-DotLink` *después* del
paso de clonar/actualizar, así que siempre quedan encima de cómo sea el
starter actual de LazyVim, no antes de que exista.

## Despliegue de dotfiles: copiados, no enlazados

Ya no hay una pasada central de "enlazar": el `install.ps1` de cada
herramienta llama directamente a `Sync-DotLink` (`lib/common.ps1`) para la
config que le corresponde (p. ej. `git/install.ps1` despliega
`git/gitconfig` -> `~/.gitconfig`). **Copia** el origen sobre el destino;
ver "Por qué no hay herramienta de orquestación externa" arriba para saber
por qué no es un symlink.

Copiar tiene un costo real: **no hay sincronización en vivo**. Con un
symlink, editar un archivo versionado de este repo se ve de inmediato en la
ruta desplegada; una copia es una foto del momento en que `Sync-DotLink` se
ejecutó por última vez para ese archivo. Si editas algo en este repo,
necesitas otra ejecución del bootstrap para que el cambio llegue a
`~/.gitconfig`, etc.

`Sync-DotLink` igualmente protege lo que ya había en un destino antes de
desplegar encima:

- **El destino no existe**: simplemente copia, no hay nada que perder.
- **El destino ya coincide con el origen** (comparado por hash de archivo;
  un árbol de directorios completo si el enlace es una carpeta, como
  `config/lua/config` de neovim): se omite por completo. Esto es lo que
  hace que volver a ejecutar el bootstrap sobre un repo sin cambios sea
  barato y silencioso, en lugar de volver a respaldar y copiar todo cada
  vez.
- **El destino existe y es distinto**: primero se mueve a
  `BACKUP_DIR/<timestamp>/<misma ruta relativa bajo home>` (`BACKUP_DIR` se
  configura en `application.properties`, por defecto `~/.local/backup`), y
  *después* se copia el origen actual encima. Esto también significa que, si
  editas un archivo versionado de este repo y vuelves a ejecutar el
  bootstrap, la versión desplegada anteriormente se respalda antes de que la
  nueva la reemplace: nunca se sobrescribe nada en silencio sin una copia de
  lo que había.

```
~/.local/backup/20260824-153000/.gitconfig
~/.local/backup/20260824-153000/.config/nvim/lua/config
```

## Telemetría y búsqueda de actualizaciones desactivadas

Este repo instala y actualiza cada herramienta (con mise o `install.ps1`),
así que la telemetría y la búsqueda de actualizaciones integradas están
desactivadas: solo agregan llamadas de red y avisos. Verificado contra el
código/la documentación de cada herramienta.

| Herramienta                   | Qué hacía por defecto                                                                                                                                        | Se desactiva con                                                                                                                                                                                                      |
| ----------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------ | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| todas                         | -                                                                                                                                                            | `DO_NOT_TRACK=1` (bootstrap, etapa de variables de entorno)                                                                                                                                                           |
| gh                            | Telemetría en cada comando; búsqueda de releases cada 24 h; búsqueda de actualizaciones de extensiones                                                       | `GH_TELEMETRY=false`, `GH_NO_UPDATE_NOTIFIER=1`, `GH_NO_EXTENSION_UPDATE_NOTIFIER=1`                                                                                                                                  |
| azure-cli                     | Telemetría de uso (`core.collect_telemetry`); encuestas. La actualización automática es opcional y se deja desactivada                                       | `AZURE_CORE_COLLECT_TELEMETRY=false`, `AZURE_OUTPUT_SHOW_SURVEY_MESSAGE=false`                                                                                                                                        |
| npm (node)                    | Búsqueda diaria de releases de npm con aviso de actualización                                                                                                | `NPM_CONFIG_UPDATE_NOTIFIER=false`                                                                                                                                                                                    |
| lazysql                       | Conteos de uso (inicio, conexión, heartbeat); búsqueda de releases                                                                                           | `LAZYSQL_NO_TELEMETRY=1`, `LAZYSQL_NO_UPDATE_CHECK=1`                                                                                                                                                                 |
| tree-sitter                   | Nada (sin telemetría, sin búsqueda de actualizaciones; solo un servidor HTTP para el playground, ningún cliente saliente, en v0.27.2)                        | -                                                                                                                                                                                                                     |
| PowerShell 7                  | Telemetría de inicio y de sesión (Application Insights), aviso de actualización al iniciar                                                                   | `POWERSHELL_TELEMETRY_OPTOUT=1`, `POWERSHELL_UPDATECHECK=Off` (las define prereq antes de que pwsh arranque por primera vez, y la etapa de entorno de `main.ps1`)                                                     |
| mise                          | Búsqueda de releases solo en `mise --version` / `mise doctor`                                                                                                | `MISE_DISABLE_UPDATE_WARNING=1` (mise 2026.11+; las versiones anteriores la ignoran)                                                                                                                                  |
| lazygit                       | Búsqueda de releases cada 14 días                                                                                                                            | `update.method: never` en `lazygit/config.yml`                                                                                                                                                                        |
| RSCode                        | Consulta del feed de releases 30 s después de iniciar y luego cada hora                                                                                      | `"update.mode": "none"` en `~/.rscode/User/settings.json`                                                                                                                                                             |
| Winc                          | Búsqueda de releases al iniciar y cada día; búsqueda de actualizaciones de plugins (sin telemetría documentada ni encontrada en sus dependencias en v0.4.0)  | `update.autoCheck: false`, `plugins.checkUpdates: false` en `%APPDATA%\winc\config.json`                                                                                                                              |
| VS Code                       | Telemetría de uso, experimentos, búsqueda de actualizaciones en segundo plano y avisos (VS Code y extensiones); `Help > Check for Updates` sigue funcionando | `telemetry.telemetryLevel: off`, `workbench.enableExperiments: false`, `update.mode: manual`, `update.showReleaseNotes: false`, `extensions.autoCheckUpdates: false`, `extensions.autoUpdate: false` (perfil Default) |
| JetBrains Toolbox             | Estadísticas de uso anónimas. Su autoactualización queda encendida: mantenerse al día y mantener los IDEs es su trabajo                                      | `"statistics": {"allow": false}` en `%LOCALAPPDATA%\JetBrains\Toolbox\.settings.json`                                                                                                                                 |
| redhat.java (VS Code, RSCode) | Telemetría de uso de Red Hat (pregunta al primer inicio)                                                                                                     | `redhat.telemetry.enabled: false`                                                                                                                                                                                     |
| LazyVim (lazy.nvim)           | `git fetch` de cada plugin al arrancar y cada hora                                                                                                           | `checker = { enabled = false }`; usa `:Lazy check` / `:Lazy update`                                                                                                                                                   |

Sin telemetría ni búsqueda de actualizaciones en: git (portable), fzf,
zoxide, yazi, tmux, atac, kubectl, Azure kubelogin, Node.js, ripgrep, fd,
rumdl (solo `rumdl vscode` busca actualizaciones; nada de aquí lo ejecuta),
jq, bat, eza, sd, d2, Neovim, rustup/cargo, zig, Maven, MCP Inspector. La telemetría de jdtls
es opcional y está desactivada por defecto. Windows Terminal no tiene un
ajuste propio: sigue el ajuste de datos de diagnóstico de Windows.

Se deja activado a propósito: la actualización del registro de Mason.
Desactivarla impediría que `ensure_installed` encuentre paquetes en una
máquina nueva.

## Toda llamada de red tiene timeout

Cada llamada a `Invoke-WebRequest`/`Invoke-RestMethod` de este repo pasa un
`-TimeoutSec` explícito, y el único lugar donde un subproceso nativo podría
colgarse para siempre (el instalador autoextraíble `.7z.exe` de Git for
Windows) está protegido con `Start-Process -PassThru` + `WaitForExit(<ms>)`
y se mata a la fuerza si no termina a tiempo. Sin esto, una conexión
atascada (sin red, un proxy corporativo, un firewall) colgaría todo el
bootstrap indefinidamente, sin error y sin pista de dónde se quedó, que es
lo que hacía este repo antes de agregar estas protecciones.

## Estructura del repo

`catalog.psd1` es el único lugar que lista cada herramienta, su
descripción, plataforma y dependencias duras, en orden de instalación. Una
herramienta simple es **declarativa** ahí (sus especificaciones de mise,
las variables de entorno que apagan su telemetría/verificación de
actualizaciones y los archivos de config que despliega) y no tiene script
propio: la instala `Install-CatalogTool` (`lib/common.ps1`). Cualquier otra
herramienta tiene una carpeta de primer nivel con un `install.ps1` que la
instala (con mise o una descarga portable) y despliega sus propios archivos
de config con `Sync-DotLink`. `main.ps1` valida el catálogo antes de
ejecutar nada (campos desconocidos, scripts o archivos de config que
faltan, dependencias de entradas posteriores) y se niega a arrancar si está
roto.

```
prereq.ps1        - Windows: instala pwsh7 (PS 5.1 de serie); no pasa el control
prereq.sh         - Linux: instala pwsh7 (bash); no pasa el control
main.ps1          - el orquestador: menú/-All/-Tool/-List, orden de etapas,
                    logs, resumen
pins.psd1         - descargas fuera de mise fijadas por versión, URL y SHA-256
catalog.psd1      - la tabla de herramientas: orden, descripciones, dependencias y
                    las herramientas declarativas (mise, variables de entorno, config)
defaults.properties    - valores por defecto versionados de todas las claves, <TOOL>__<SETTING>, agrupadas por herramienta (dirs WINDOWS__/LINUX__, GIT__, JAVA__, versiones <TOOL>__VERSION, atajos FOLDER__, ...)
application.properties - valores por máquina que sobrescriben defaults.properties (en el gitignore)
application-sample.properties - todas las claves, incluidas las opcionales, comentadas (versionado)
lib/
  common.ps1      - funciones compartidas (Write-Log, Invoke-Stage, Sync-DotLink,
                    Get-AppConfig, Get-AppConfigValue,
                    Get-BootstrapPaths, Get-Pin, Save-PinnedDownload,
                    Install-PinnedZip, Add-UserPath, Set-UserEnvVar,
                    Invoke-ExternalCommand, Get-LocalJdkInfo,
                    Get-LocalMavenInfo, Set-MiseLink, Import-ToolCatalog,
                    Install-CatalogTool)
<tool>/
  install.ps1    - solo herramientas con script: la instala y despliega su config con Sync-DotLink
  README.md      - guía rápida en inglés (opcional)
  README.es.md   - la misma guía en español
  <config files> - lo que despliegue esa herramienta (su install.ps1 o el Sync del catálogo)
```

## Agregar una herramienta nueva

1. Agrega una entrada a `catalog.psd1`, en orden de instalación: `Name`,
   `Description`, sus dependencias duras (`Needs = @('mise')` si la instala
   mise) y `Hard = $true` solo si algo posterior realmente no puede
   funcionar sin ella, como `mise`/`git`. Agrega su `<NAME>__INSTALL=true`
   (o `false`: desactivada por defecto, entrada al final) a
   `defaults.properties` y, comentada, a `application-sample.properties`: el
   catálogo no carga sin ella.
2. Si la instala mise y no necesita nada más que variables de entorno y
   archivos de config, déjala **declarativa**: `Mise = @('<spec>')` (nombre
   corto del registro, `aqua:<owner>/<repo>` o `github:<owner>/<repo>`),
   `Env = @{ NAME = 'value' }` para sus interruptores de
   telemetría/actualizaciones, y
   `Sync = @(@{ Source = '<tool>/<file>'; Target = '~/...' })` para su config.
   Si no, crea `<tool>/install.ps1` (una descarga portable como `git`, con
   ramas `$IsWindows`/`$IsLinux` solo donde los dos SO realmente difieren)
   y despliega su config con
   `Sync-DotLink -Source ... -Target ... -BackupDir $paths.BackupDir`.
   Prueba una herramienta con `pwsh ./main.ps1 -Tool <name>`.
3. Si quieres poner tus *propios* ajustes encima de un repo clonado (como
   hace este repo con neovim/LazyVim), clónalo/actualízalo primero y después
   llama a `Sync-DotLink` solo para las subcarpetas/archivos que sobrescribes,
   siempre en ese orden, para que el clon exista antes de que tus ajustes
   caigan encima.
4. Si escribes un `<tool>/README.md`, agrega también su traducción
   `<tool>/README.es.md` (ver "Documentación en dos idiomas" más abajo).

## Documentación en dos idiomas

El inglés es el idioma principal: cada `README.md` (y
`neovim/TROUBLESHOOTING.md`) es la fuente de verdad. Al lado hay un
`.es.md` con la misma estructura en español, y la primera línea bajo el
título de cada uno enlaza con el otro idioma. Comandos, nombres de
claves, atajos, rutas y mensajes de log no se traducen: son los que
imprime y espera el código. Si un `.es.md` y su original en inglés no
coinciden, manda el inglés.

## Trampas conocidas

- No vuelvas a nombrar un archivo versionado `mise/config.toml` dentro de
  este repo si lo amplías: el propio `mise` reconoce `mise/config.toml`
  (relativo al directorio actual) como uno de sus nombres de archivo de
  config de proyecto local, así que tener uno en la raíz del repo hace que
  cada invocación de `mise` desde dentro del repo pida "confiar" en él y lo
  cargue como si fuera una config de proyecto. Las versiones de las
  herramientas se fijan en su lugar con el `install.ps1` de cada una
  ejecutando `mise use --global <tool>`, que escribe directamente en la
  config global real de mise (`~/.config/mise/config.toml`): no hace falta
  ninguna config de mise versionada en el repo.
- `git/gitconfig` viene sin `user.name`/`user.email`: la identidad es por
  máquina: pon `GIT__NAME`/`GIT__EMAIL` en `application.properties` y ejecuta
  `pwsh ./main.ps1 -Tool git`, que los escribe en `~/.gitconfig.local`
  (incluido por el `~/.gitconfig` desplegado). No los pongas en el archivo
  versionado.
- Si `main.ps1` se ejecuta directamente con Windows PowerShell 5.1 en lugar
  de `pwsh`, falla de inmediato con un error claro (necesita pwsh7; ver
  `#Requires -Version 7.0` al principio del archivo) en lugar de fallar de
  forma confusa a mitad de camino.
