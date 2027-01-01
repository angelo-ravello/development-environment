#!/usr/bin/env bash
# PREREQUISITE step for Linux. Runs under plain bash - nothing else is
# guaranteed to exist yet on a brand new machine.
#
# Its ONLY job is to get PowerShell 7 (pwsh) installed (no sudo/root). It
# does NOT run the tool installs: when it finishes, open a NEW terminal (so
# the updated PATH is picked up) and run main.ps1 - `pwsh ./main.ps1` for
# the interactive menu, or `pwsh ./main.ps1 -All` for everything. main.ps1
# assumes pwsh7 and is the single script (shared with Windows) that
# installs the tools, with no external orchestration tool involved.
#
# Lives at the repo root, so the repo root is simply this script's own
# directory.
#
# This script is intentionally self-contained (no shared common.sh) for the
# same reason prereq.ps1 doesn't dot-source common.ps1: it has to run before
# pwsh7 exists, so it can't reuse the pwsh7-only helpers. Duplicating this
# one small "download+extract pwsh7" block (and a matching small log
# function) is the one deliberate piece of duplication in this repo;
# everything past this point lives in exactly one place (main.ps1 +
# every tool's install.ps1, all pwsh7).
set -euo pipefail

# Same "[yyyy-MM-dd HH:mm:ss.fff] [LEVEL] [tag] message" format (and same
# WARN=yellow/ERROR=red coloring) every other script in this repo uses
# (lib/common.ps1's Write-Log) - duplicated here in its own tiny form
# since this script can't dot-source common.ps1 (see the header comment
# above for why). Requires GNU date (%3N for milliseconds), which ships by
# default on Ubuntu.
log() {
  local level="INFO" message color="" reset=""
  if [ "$#" -ge 2 ]; then level="$1"; message="$2"; else message="$1"; fi
  case "$level" in
    WARN)  color='\033[0;33m' ;;
    ERROR) color='\033[0;31m' ;;
  esac
  [ -n "$color" ] && reset='\033[0m'
  # To stderr, always: get_config_value / resolve_configured_path return
  # their result on stdout via command substitution, so any log line that
  # went to stdout would be swallowed into that captured value instead of
  # reaching the terminal - which is exactly how a fatal "looks like a
  # Windows path" error from resolve_configured_path used to vanish, the
  # script just exiting 1 with no message.
  printf '%b[%s] [%-5s] [prereq] %s%b\n' "$color" "$(date '+%Y-%m-%d %H:%M:%S.%3N')" "$level" "$message" "$reset" >&2
}

log "Running under bash $BASH_VERSION (pwsh7 is not installed yet)"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$SCRIPT_DIR"
log "Dotfiles repo: $REPO_ROOT"

# --- Step 0: <repo root>/application.properties - interactive configuration -
# Same files main.ps1 reads later via Get-AppConfig (defaults.properties +
# application.properties) - parsed here with grep/cut since pwsh7 doesn't
# exist yet to use the PowerShell-side parser.
#
# Keys use a "<SECTION>__<KEY>" form; this script reads/asks only the LINUX__
# section (DOWNLOADS_DIR, INSTALL_DIR, BACKUP_DIR) plus GIT__NAME/GIT__EMAIL/GIT__SSL_VERIFY and JAVA__VERSIONS/JAVA__DEFAULT.
# ALL EIGHT are required (non-empty) - main.ps1 refuses to run otherwise. Two more
# keys, JAVA__LOCAL_PATHS and MAVEN__LOCAL_PATH, are OPTIONAL (may be empty or absent).
# When non-empty each path must exist and hold bin/java(.exe) / bin/mvn(.cmd); no
# versions are detected here (java/install.ps1 and maven/install.ps1 do that).
# A third optional key, FOLDER__SHORTCUTS, only has its path SHAPES validated here
# (absolute Linux path or "~"); yazi/install.ps1 skips folders that don't exist.
# Two more optional keys pin tool versions: RUST__VERSION (an exact x.y.z) and
# NODE__VERSION (an exact x.y.z, e.g. 26.15.1); empty = latest Rust / Node LTS.
# Each path is an absolute Linux path (e.g. "/opt/tools/download") or a
# relative fragment joined with $HOME - see defaults.properties.
#
# Two layers: defaults.properties (tracked, every key's default) and
# application.properties (per machine, gitignored, only overrides). A key
# PRESENT in application.properties wins, even when empty.
# Interactive session (stdin is a terminal):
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
CONFIG_FILE="$REPO_ROOT/application.properties"
DEFAULTS_FILE="$REPO_ROOT/defaults.properties"
PATH_KEYS="LINUX__DOWNLOADS_DIR LINUX__INSTALL_DIR LINUX__BACKUP_DIR"
REQUIRED_KEYS="$PATH_KEYS GIT__NAME GIT__EMAIL GIT__SSL_VERIFY JAVA__VERSIONS JAVA__DEFAULT"
# The ONLY keys allowed to be empty/absent: local JDK homes (";"-separated), a
# local Maven home (empty = download them with mise instead) and FOLDER__SHORTCUTS
# (";"-separated folders for yazi's "g 1".."g 9"; empty = no shortcuts).
# RUST__VERSION / NODE__VERSION are optional version pins (empty = latest / LTS);
# RUST__TARGETS optional extra rustup targets (comma-separated, empty = none);
# RUST__BUILD_TOOLS auto | msvc | gnu (empty = auto; only Windows acts on it).
OPTIONAL_KEYS="JAVA__LOCAL_PATHS MAVEN__LOCAL_PATH RUST__VERSION RUST__TARGETS RUST__BUILD_TOOLS NODE__VERSION FOLDER__SHORTCUTS"
# Tool version pins (<TOOL>__VERSION, <TOOL>__<PART>_VERSION): every one
# defaults.properties has - optional (empty = latest), validated, kept when
# saving, but not asked by "e" (edit them in application.properties by hand).
# RUST__VERSION / NODE__VERSION are named like pins but have their own rules
# (copy of lib/common.ps1's Test-VersionPinKey).
is_version_pin() {
  case "$1" in RUST__VERSION|NODE__VERSION) return 1 ;; esac
  printf '%s' "$1" | grep -qE '^[A-Z0-9_]+__([A-Z0-9_]*_)?VERSION$'
}
# Install switches (<TOOL>__INSTALL = true/false): every one defaults.properties
# has - required true/false, validated, kept when saving, not asked by "e"
# (copy of lib/common.ps1's Test-InstallKey).
is_install_switch() {
  printf '%s' "$1" | grep -qE '^[A-Z0-9_]+__INSTALL$'
}
DEFAULT_KEY_ORDER=""
[ -f "$DEFAULTS_FILE" ] && DEFAULT_KEY_ORDER="$( { grep -oE '^[[:space:]]*[A-Za-z0-9_]+__[A-Za-z0-9_]+[[:space:]]*=' "$DEFAULTS_FILE" || true; } | tr -d ' \t\r=' | awk '!seen[$0]++' | paste -sd' ' -)"
VERSION_KEYS=""
for key in $DEFAULT_KEY_ORDER; do if is_version_pin "$key"; then VERSION_KEYS="$VERSION_KEYS $key"; fi; done
INSTALL_KEYS=""
for key in $DEFAULT_KEY_ORDER; do if is_install_switch "$key"; then INSTALL_KEYS="$INSTALL_KEYS $key"; fi; done
EDIT_KEYS="$REQUIRED_KEYS $OPTIONAL_KEYS"
OPTIONAL_KEYS="$OPTIONAL_KEYS$VERSION_KEYS$INSTALL_KEYS"
# In defaults.properties order (grouped by tool), then any other known key.
KNOWN_SET=" $REQUIRED_KEYS $OPTIONAL_KEYS "
ALL_KEYS=""
for key in $DEFAULT_KEY_ORDER; do case "$KNOWN_SET" in *" $key "*) ALL_KEYS="$ALL_KEYS $key" ;; esac; done
for key in $KNOWN_SET; do case " $ALL_KEYS " in *" $key "*) ;; *) ALL_KEYS="$ALL_KEYS $key" ;; esac; done
ALL_KEYS="${ALL_KEYS# }"

tool_version_error() {
  # $1 = key, $2 = value. Prints an error for a non-empty, malformed version
  # pin (RUST__VERSION / NODE__VERSION = an exact x.y.z) or an install switch
  # that is not true/false (empty included); nothing when fine.
  case "$1" in *__INSTALL) printf '%s' "$2" | grep -qiE '^(true|false)$' || printf "'%s' must be true or false" "$2"; return 0 ;; esac
  [ -z "$2" ] && return 0
  case "$1" in
    RUST__VERSION) printf '%s' "$2" | grep -qE '^[0-9]+\.[0-9]+\.[0-9]+$' || printf "'%s' must be an exact Rust version like 1.101.0, or empty" "$2" ;;
    NODE__VERSION) printf '%s' "$2" | grep -qE '^[0-9]+\.[0-9]+\.[0-9]+$' || printf "'%s' must be an exact Node.js version like 26.15.1, or empty" "$2" ;;
    *_VERSION) printf '%s' "$2" | grep -qE '^[0-9A-Za-z][0-9A-Za-z._+-]*$' || printf "'%s' must be a version like 1.2.3, or empty (= latest)" "$2" ;;
    RUST__BUILD_TOOLS) printf '%s' "$2" | grep -qiE '^(auto|msvc|gnu)$' || printf "'%s' must be auto, msvc or gnu, or empty (= auto)" "$2" ;;
    RUST__TARGETS) printf '%s' "$2" | grep -qE '^[a-z0-9_.-]+([[:space:]]*,[[:space:]]*[a-z0-9_.-]+)*$' || printf "'%s' must be comma-separated rustup targets like aarch64-linux-android,x86_64-linux-android, or empty" "$2" ;;
  esac
}

local_paths_error() {
  # $1 = key, $2 = value. Prints an error message when the OPTIONAL value is
  # non-empty and any ";"-separated path is not an existing absolute Linux
  # path holding bin/java (JAVA__LOCAL_PATHS) or bin/mvn (MAVEN__LOCAL_PATH).
  # Prints nothing when fine. Versions are NOT detected here.
  local key="$1" value="$2" exe="mvn" part p
  [ "$key" = "JAVA__LOCAL_PATHS" ] && exe="java"
  local IFS=';'
  for part in $value; do
    p="${part#"${part%%[![:space:]]*}"}"; p="${p%"${p##*[![:space:]]}"}"
    p="${p#\"}"; p="${p%\"}"
    [ -n "$p" ] || continue
    case "$p" in
      [A-Za-z]:'\'*|[A-Za-z]:/*|'\\'*|[A-Za-z]:*) printf "'%s' looks like a Windows path. Use an absolute Linux path (e.g. /opt/jdk-21)." "$p"; return 0 ;;
      /*) ;;
      *) printf "'%s' must be an absolute path (starting with /)." "$p"; return 0 ;;
    esac
    if [ ! -d "$p" ]; then printf "'%s' does not exist or is not a folder." "$p"; return 0; fi
    if [ ! -f "$p/bin/$exe" ]; then printf "'%s' has no bin/%s - it is not a valid home." "$p" "$exe"; return 0; fi
  done
}

shortcuts_error() {
  # $1 = a FOLDER__SHORTCUTS value. Prints an error message when it is non-empty
  # and any ";"-separated entry is not "~", "~/..." or an absolute Linux path.
  # Prints nothing when fine. Existence is NOT checked.
  local part p
  local IFS=';'
  for part in $1; do
    p="${part#"${part%%[![:space:]]*}"}"; p="${p%"${p##*[![:space:]]}"}"
    p="${p#\"}"; p="${p%\"}"
    [ -n "$p" ] || continue
    case "$p" in
      '~'|'~/'*|/*) ;;
      [A-Za-z]:*|'\'*) printf "'%s' looks like a Windows path. Use an absolute Linux path (e.g. /opt/projects) or start with ~." "$p"; return 0 ;;
      *) printf "'%s' must be an absolute path (starting with /) or start with ~ (your home folder)." "$p"; return 0 ;;
    esac
  done
}

is_interactive() { [ "${DEVENV_FORCE_INTERACTIVE:-}" = "1" ] || [ -t 0 ]; }

java_versions_norm() {
  # $1 = a JAVA__VERSIONS value ("8, 11,17"). Prints it normalized (sorted
  # ascending, de-duplicated, comma-separated, no spaces); prints nothing when
  # empty or when any entry is not a positive integer.
  local rest part out=""
  case "$1" in *[![:space:]]*) ;; *) return 0 ;; esac
  rest="$1,"
  while [ -n "$rest" ]; do
    part="${rest%%,*}"; rest="${rest#*,}"
    part="${part#"${part%%[![:space:]]*}"}"; part="${part%"${part##*[![:space:]]}"}"
    case "$part" in ''|0*|*[!0-9]*) return 0 ;; esac
    [ "${#part}" -le 4 ] || return 0
    out="$out$part"$'\n'
  done
  printf '%s' "$out" | sort -nu | paste -sd, -
}

java_default_in_list() {
  # $1 = default value, $2 = normalized list. Succeeds when $1 is a positive
  # integer present in the list.
  case "$1" in ''|0*|*[!0-9]*) return 1 ;; esac
  case ",$2," in *",$1,"*) return 0 ;; *) return 1 ;; esac
}

current_java_versions() {
  # The list JAVA__DEFAULT must belong to: a fresh answer if there is one,
  # else the effective value when valid, else defaults.properties'. Normalized.
  local v=""
  if [ -n "${VAL_JAVA__VERSIONS:-}" ]; then v="$(java_versions_norm "$VAL_JAVA__VERSIONS")"; fi
  if [ -z "$v" ]; then v="$(java_versions_norm "$(get_config_value JAVA__VERSIONS)")"; fi
  if [ -z "$v" ]; then v="$(java_versions_norm "$(get_config_value JAVA__VERSIONS "$DEFAULTS_FILE")")"; fi
  printf '%s' "$v"
}

has_key() {
  # $1 = key, $2 = file. Succeeds when the file exists and has a KEY= line.
  [ -f "$2" ] && sed "1s/^$(printf '\357\273\277')//" "$2" | grep -qE "^[[:space:]]*${1}[[:space:]]*="
}

get_config_value() {
  # $1 = full key, $2 = file. Prints the trimmed value of the first matching
  # KEY=value line (empty if missing or empty). Without $2: the EFFECTIVE
  # value - application.properties when it has the key (even empty), else
  # defaults.properties. The `|| true` keeps `set -e`/pipefail from aborting
  # on grep's no-match.
  local key="$1" file="${2:-}"
  if [ -z "$file" ]; then
    if has_key "$key" "$CONFIG_FILE"; then file="$CONFIG_FILE"; else file="$DEFAULTS_FILE"; fi
  fi
  [ -f "$file" ] || return 0
  # A UTF-8 BOM (Windows editors) on line 1 is stripped so a first-line key still matches.
  { sed "1s/^$(printf '\357\273\277')//" "$file" | grep -E "^[[:space:]]*${key}[[:space:]]*=" || true; } \
    | head -n1 | cut -d= -f2- | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' -e 's/\r$//'
}

path_shape_error() {
  # $1 = value. Prints an error message when it is not a valid Linux path
  # shape (relative fragment or /absolute); prints nothing when fine. The
  # '\' below is quoted deliberately - an unquoted \ in a case pattern
  # matches two literal backslashes, not one.
  case "$1" in
    [A-Za-z]:'\'*|[A-Za-z]:/*|'\\'*|[A-Za-z]:*)
      printf "'%s' looks like a Windows path. Use a Linux path (e.g. /opt/tools/...) or a path relative to your home folder." "$1" ;;
  esac
}

resolve_configured_path() {
  # $1 = full key name (for error messages), $2 = raw value
  local key="$1" value="$2" msg
  msg="$(path_shape_error "$value")"
  if [ -n "$msg" ]; then
    log "ERROR" "$key is invalid: $msg"
    exit 1
  fi
  case "$value" in
    /*) printf '%s' "$value" ;;
    *) printf '%s/%s' "$HOME" "$value" ;;
  esac
}

check_writable() {
  # $1 = dir. Creates it (no sudo) and proves it is writable; on failure
  # prints the error text and returns 1.
  local dir="$1" out probe
  if ! out="$(mkdir -p "$dir" 2>&1)"; then printf '%s' "$out"; return 1; fi
  probe="$dir/.devenv-write-test-$$"
  if ! out="$( { : > "$probe"; } 2>&1 )"; then printf '%s' "$out"; return 1; fi
  rm -f "$probe"
}

ask() {
  # $1 = prompt, $2 = default. Result in ANSWER (global: stdout is reserved).
  local line
  if [ -n "$2" ]; then printf '%s [%s]: ' "$1" "$2" >&2; else printf '%s: ' "$1" >&2; fi
  if ! IFS= read -r line && [ -z "$line" ]; then
    printf '\n' >&2
    log "ERROR" "Input closed before the configuration questions were answered"
    exit 1
  fi
  line="${line%$'\r'}"
  line="${line#"${line%%[![:space:]]*}"}"
  line="${line%"${line##*[![:space:]]}"}"
  ANSWER="${line:-$2}"
}

ask_setting() {
  # $1 = key, $2 = default. Loops until the answer is non-empty and valid.
  local key="$1" default="$2" msg resolved err
  while :; do
    case "$key" in
      JAVA__LOCAL_PATHS|MAVEN__LOCAL_PATH)
        # Optional: Enter = the shown default (empty when none), "-" clears it.
        ask "$key (optional: existing home(s)$([ "$key" = JAVA__LOCAL_PATHS ] && printf ', separated by semicolons'); Enter = none/keep, - clears)" "$default"
        [ "$ANSWER" = "-" ] && ANSWER=""
        msg="$(local_paths_error "$key" "$ANSWER")"
        if [ -n "$msg" ]; then log "WARN" "$key: $msg"; continue; fi
        return 0 ;;
      RUST__VERSION|RUST__TARGETS|RUST__BUILD_TOOLS|NODE__VERSION|*_VERSION|*__INSTALL)
        # Optional: Enter = the shown default (empty when none), "-" clears it.
        if is_install_switch "$key"; then
          ask "$key (true or false: install this tool with -All / the dashboard's I; Enter = keep)" "$default"
        elif is_version_pin "$key"; then
          ask "$key (optional: exact version to pin, e.g. 1.2.3; empty = latest; Enter = keep, - clears)" "$default"
        elif [ "$key" = RUST__BUILD_TOOLS ]; then
          ask "RUST__BUILD_TOOLS (optional: auto, msvc or gnu - only used on Windows; empty = auto; Enter = keep, - clears)" "$default"
        elif [ "$key" = RUST__TARGETS ]; then
          ask "RUST__TARGETS (optional: extra rustup targets, comma-separated, e.g. aarch64-linux-android,x86_64-linux-android; empty = none; Enter = keep, - clears)" "$default"
        elif [ "$key" = RUST__VERSION ]; then
          ask "RUST__VERSION (optional: exact Rust version to pin, e.g. 1.101.0; empty = latest; Enter = keep, - clears)" "$default"
        else
          ask "NODE__VERSION (optional: exact Node.js version to pin, e.g. 26.15.1; empty = newest LTS; Enter = keep, - clears)" "$default"
        fi
        [ "$ANSWER" = "-" ] && ANSWER=""
        msg="$(tool_version_error "$key" "$ANSWER")"
        if [ -n "$msg" ]; then log "WARN" "$key: $msg"; continue; fi
        return 0 ;;
      FOLDER__SHORTCUTS)
        # Optional: Enter = the shown default (empty when none), "-" clears it.
        ask "FOLDER__SHORTCUTS (optional: up to 9 folders for yazi's g 1..g 9 and nav's t, separated by semicolons; absolute or ~; Enter = none/keep, - clears)" "$default"
        [ "$ANSWER" = "-" ] && ANSWER=""
        msg="$(shortcuts_error "$ANSWER")"
        if [ -n "$msg" ]; then log "WARN" "$key: $msg"; continue; fi
        return 0 ;;
      GIT__NAME)  ask "GIT__NAME (your git user.name)" "$default" ;;
      GIT__EMAIL) ask "GIT__EMAIL (your git user.email)" "$default" ;;
      GIT__SSL_VERIFY) ask "GIT__SSL_VERIFY (verify git HTTPS certificates: true or false)" "$default" ;;
      JAVA__VERSIONS) ask "JAVA__VERSIONS (comma-separated Temurin majors)" "$default" ;;
      JAVA__DEFAULT)  ask "JAVA__DEFAULT (system default, one of the versions)" "$default" ;;
      *)          ask "$key" "$default" ;;
    esac
    if [ -z "$ANSWER" ]; then log "WARN" "$key is required and cannot be empty."; continue; fi
    case "$key" in
      GIT__NAME) return 0 ;;
      GIT__SSL_VERIFY)
        ANSWER="$(printf '%s' "$ANSWER" | tr '[:upper:]' '[:lower:]')"
        case "$ANSWER" in
          true) return 0 ;;
          false)
            log "WARN" "GIT__SSL_VERIFY=false turns OFF certificate verification for EVERY git HTTPS remote: credentials and code become exposed to man-in-the-middle attacks. Prefer the system certificate store, http.sslCAInfo or a per-host override (see git/README.md)."
            return 0 ;;
          *) log "WARN" "GIT__SSL_VERIFY '$ANSWER' must be true or false."; continue ;;
        esac ;;
      JAVA__VERSIONS)
        msg="$(java_versions_norm "$ANSWER")"
        if [ -z "$msg" ]; then log "WARN" "JAVA__VERSIONS '$ANSWER' must be a comma-separated list of positive integers (e.g. 8,11,17,21,25)."; continue; fi
        ANSWER="$msg"
        return 0 ;;
      JAVA__DEFAULT)
        msg="$(current_java_versions)"
        case "$ANSWER" in ''|0*|*[!0-9]*) log "WARN" "JAVA__DEFAULT '$ANSWER' must be a positive integer."; continue ;; esac
        if ! java_default_in_list "$ANSWER" "$msg"; then log "WARN" "JAVA__DEFAULT $ANSWER is not in JAVA__VERSIONS ($msg)."; continue; fi
        return 0 ;;
      GIT__EMAIL)
        case "$ANSWER" in
          *@*) return 0 ;;
          *) log "WARN" "GIT__EMAIL '$ANSWER' must contain '@'."; continue ;;
        esac ;;
    esac
    msg="$(path_shape_error "$ANSWER")"
    if [ -n "$msg" ]; then log "WARN" "$key: $msg"; continue; fi
    resolved="$(resolve_configured_path "$key" "$ANSWER")"
    if ! err="$(check_writable "$resolved")"; then
      log "WARN" "$key: cannot create/write '$resolved': $err"
      continue
    fi
    log "$key -> $resolved"
    return 0
  done
}

config_text() {
  # Prints the WHOLE local file: a short header, the git identity and only the
  # keys whose value differs from defaults.properties, grouped by section.
  # Never edited in place: other-OS/unknown keys and old comments are dropped.
  # A value comes from VAL_<key> (a fresh answer) when set, else from the
  # effective configuration.
  local key var value section="" prefix
  printf '%s\n' \
    "# Per-machine overrides, generated by prereq.sh (Linux). Gitignored." \
    "# Only your git identity and the values that differ from defaults.properties" \
    "# (tracked: every key, its default and its documentation) are listed here;" \
    "# any other key follows defaults.properties. Add a key to override it on this" \
    "# machine (an empty value is an override too), delete it to follow the" \
    "# default again, or re-run prereq.sh to be asked."
  for key in $ALL_KEYS; do
    var="VAL_$key"
    if [ -n "${!var+x}" ]; then value="${!var}"; else value="$(get_config_value "$key")"; fi
    [ "$key" = GIT__SSL_VERIFY ] && value="$(printf '%s' "$value" | tr '[:upper:]' '[:lower:]')"
    case "$key" in
      GIT__NAME|GIT__EMAIL) ;;
      *) if has_key "$key" "$DEFAULTS_FILE" && [ "$value" = "$(get_config_value "$key" "$DEFAULTS_FILE")" ]; then continue; fi ;;
    esac
    prefix="${key%%__*}"
    if [ "$prefix" != "$section" ]; then printf '\n'; section="$prefix"; fi
    printf '%s=%s\n' "$key" "$value"
  done
}

write_config() {
  # Values are computed BEFORE the file is overwritten.
  local key tmp
  tmp="$(mktemp)"
  config_text > "$tmp"
  cat "$tmp" > "$CONFIG_FILE"
  rm -f "$tmp"
  for key in $ALL_KEYS; do unset "VAL_$key"; done
}

value_source() {
  # $1 = key. "default" / "override" marker for the settings table.
  if ! has_key "$1" "$CONFIG_FILE"; then printf 'default'; return 0; fi
  if has_key "$1" "$DEFAULTS_FILE" && [ "$(get_config_value "$1" "$CONFIG_FILE")" = "$(get_config_value "$1" "$DEFAULTS_FILE")" ]; then printf 'default'; return 0; fi
  printf 'override'
}

extra_keys() {
  # $1 = file. Prints the keys outside this OS's block and GIT__* (the other
  # OS's block or unknown ones), space separated. A missing file has none.
  local key out=""
  [ -f "$1" ] || return 0
  while IFS= read -r key; do
    case " $ALL_KEYS " in *" $key "*) ;; *) out="$out $key" ;; esac
  done < <(sed "1s/^$(printf '\357\273\277')//" "$1" | { grep -oE '^[[:space:]]*[A-Za-z0-9_]+[[:space:]]*=' || true; } | tr -d ' \t\r=' | sort -u)
  printf '%s' "${out# }"
}

default_for() {
  # $1 = key. The effective value if valid, else defaults.properties' (paths)
  # or `git config --global` (git identity).
  local key="$1" value
  value="$(get_config_value "$key")"
  case "$key" in
    JAVA__LOCAL_PATHS|MAVEN__LOCAL_PATH|FOLDER__SHORTCUTS|RUST__VERSION|RUST__TARGETS|RUST__BUILD_TOOLS|NODE__VERSION|*_VERSION|*__INSTALL) ;;   # optional: as is
    GIT__NAME)  [ -z "$value" ] && command -v git >/dev/null 2>&1 && value="$(git config --global user.name 2>/dev/null || true)" ;;
    GIT__EMAIL) [ -z "$value" ] && command -v git >/dev/null 2>&1 && value="$(git config --global user.email 2>/dev/null || true)" ;;
    GIT__SSL_VERIFY)
      value="$(printf '%s' "$value" | tr '[:upper:]' '[:lower:]')"
      case "$value" in true|false) ;; *) value="true" ;; esac ;;
    JAVA__VERSIONS) value="$(current_java_versions)" ;;
    JAVA__DEFAULT)
      local list base_default
      list="$(current_java_versions)"
      if ! java_default_in_list "$value" "$list"; then
        base_default="$(get_config_value JAVA__DEFAULT "$DEFAULTS_FILE")"
        if java_default_in_list "$base_default" "$list"; then value="$base_default"; else value="${list##*,}"; fi
      fi ;;
    *)
      if [ -n "$value" ] && [ -n "$(path_shape_error "$value")" ]; then value=""; fi
      [ -z "$value" ] && value="$(get_config_value "$key" "$DEFAULTS_FILE")" ;;
  esac
  printf '%s' "$value"
}

invalid_keys() {
  # Prints the keys whose EFFECTIVE value is missing/empty/invalid. Optional
  # keys may be empty; a non-empty one must pass its own check.
  local key value out=""
  for key in $OPTIONAL_KEYS; do
    value="$(get_config_value "$key")"
    case "$key" in
      FOLDER__SHORTCUTS) [ -n "$(shortcuts_error "$value")" ] && out="$out $key" ;;
      RUST__VERSION|RUST__TARGETS|RUST__BUILD_TOOLS|NODE__VERSION|*_VERSION|*__INSTALL) [ -n "$(tool_version_error "$key" "$value")" ] && out="$out $key" ;;
      *) [ -n "$(local_paths_error "$key" "$value")" ] && out="$out $key" ;;
    esac
  done
  for key in $REQUIRED_KEYS; do
    value="$(get_config_value "$key")"
    if [ -z "$value" ]; then out="$out $key"; continue; fi
    case "$key" in
      GIT__NAME) ;;
      GIT__EMAIL) case "$value" in *@*) ;; *) out="$out $key" ;; esac ;;
      GIT__SSL_VERIFY) case "$(printf '%s' "$value" | tr '[:upper:]' '[:lower:]')" in true|false) ;; *) out="$out $key" ;; esac ;;
      JAVA__VERSIONS) [ -n "$(java_versions_norm "$value")" ] || out="$out $key" ;;
      JAVA__DEFAULT) java_default_in_list "$value" "$(java_versions_norm "$(get_config_value JAVA__VERSIONS)")" || out="$out $key" ;;
      *) [ -n "$(path_shape_error "$value")" ] && out="$out $key" ;;
    esac
  done
  printf '%s' "${out# }"
}

ask_and_store() {
  # $@ = keys to ask. Answers are collected first, then the file is rebuilt.
  local key
  for key in "$@"; do
    ask_setting "$key" "$(default_for "$key")"
    printf -v "VAL_$key" '%s' "$ANSWER"
  done
  write_config
}

INTERACTIVE=0
is_interactive && INTERACTIVE=1
BLOCKS_TEXT="LINUX__, GIT__, JAVA__, MAVEN__, RUST__, NODE__ and FOLDER__"

if [ ! -f "$DEFAULTS_FILE" ]; then
  log "ERROR" "Missing $DEFAULTS_FILE (tracked defaults) - is the repo complete?"
  exit 1
fi

if [ ! -f "$CONFIG_FILE" ] && [ "$INTERACTIVE" = 0 ]; then
  # Only the (empty) git identity: the check below then fails by design.
  write_config
  log "Non-interactive session: created $CONFIG_FILE with an empty git identity (everything else follows defaults.properties)."
fi

if [ "$INTERACTIVE" = 1 ]; then
  if [ ! -f "$CONFIG_FILE" ]; then
    log "No application.properties yet - everything follows defaults.properties except what you set for this machine. Answer the questions below (Enter keeps the [default])."
  fi
  EXTRA_WARNED=0
  while :; do
    MISSING="$(invalid_keys)"
    EXTRA="$(extra_keys "$CONFIG_FILE")"
    if [ -n "$EXTRA" ] && [ "$EXTRA_WARNED" = 0 ]; then
      log "WARN" "$CONFIG_FILE has key(s) outside the $BLOCKS_TEXT blocks (other OS or unknown): ${EXTRA// /, }. They will be REMOVED when the file is saved below."
      EXTRA_WARNED=1
    fi
    if [ -n "$MISSING" ]; then
      log "WARN" "Missing/empty/invalid value(s): ${MISSING// /, } - asking for them now."
      # shellcheck disable=SC2086
      ask_and_store $MISSING
      log "Saved $CONFIG_FILE."
      continue
    fi
    log "Settings (defaults.properties + overrides from $CONFIG_FILE):"
    for key in $ALL_KEYS; do
      shown="$(get_config_value "$key")"
      case " $PATH_KEYS " in *" $key "*) shown="$(resolve_configured_path "$key" "$shown")" ;; esac
      printf '  %-33s %-9s %s\n' "$key" "$(value_source "$key")" "$shown" >&2
    done
    CHOICE=""
    while [ -z "$CHOICE" ]; do
      ask "Use these settings? [Y/n/e]" "y"
      case "$(printf '%s' "$ANSWER" | tr '[:upper:]' '[:lower:]')" in
        y|yes) CHOICE="y" ;;
        n|no) CHOICE="n" ;;
        e|edit) CHOICE="e" ;;
        *) log "WARN" "Please answer Y, n or e." ;;
      esac
    done
    if [ "$CHOICE" = "y" ]; then
      # Confirmed: normalize the file to overrides only (drops other-OS/unknown
      # keys and values equal to defaults.properties) when that changes it.
      CURRENT=""
      [ -f "$CONFIG_FILE" ] && CURRENT="$(cat "$CONFIG_FILE")"
      if [ "$(config_text)" != "$CURRENT" ]; then
        write_config
        log "Saved $CONFIG_FILE with only your git identity and the overrides."
      fi
      break
    fi
    if [ "$CHOICE" = "n" ]; then
      log "WARN" "Aborted by user: nothing was installed and $CONFIG_FILE was left untouched. Edit it and re-run prereq.sh."
      exit 1
    fi
    # shellcheck disable=SC2086
    ask_and_store $EDIT_KEYS
    log "Saved $CONFIG_FILE."
  done
else
  EXTRA="$(extra_keys "$CONFIG_FILE")"
  if [ -n "$EXTRA" ]; then
    log "WARN" "$CONFIG_FILE has key(s) outside the $BLOCKS_TEXT blocks (other OS or unknown): ${EXTRA// /, }. Left untouched (non-interactive); an interactive prereq run removes them."
  fi
  MISSING="$(invalid_keys)"
  if [ -n "$MISSING" ]; then
    log "ERROR" "Non-interactive session and missing/empty/invalid value(s): ${MISSING// /, }. Set them in $CONFIG_FILE (see defaults.properties) or run prereq.sh from an interactive terminal."
    exit 1
  fi
  log "Non-interactive session: using defaults.properties + $CONFIG_FILE as is, no questions asked."
fi

# Resolve AFTER the prompts, so everything below (pwsh7 download/install)
# uses the confirmed values.
DOWNLOADS_DIR="$(resolve_configured_path LINUX__DOWNLOADS_DIR "$(get_config_value LINUX__DOWNLOADS_DIR)")"
INSTALL_DIR="$(resolve_configured_path LINUX__INSTALL_DIR "$(get_config_value LINUX__INSTALL_DIR)")"
BACKUP_DIR="$(resolve_configured_path LINUX__BACKUP_DIR "$(get_config_value LINUX__BACKUP_DIR)")"
mkdir -p "$DOWNLOADS_DIR" "$INSTALL_DIR"
log "DownloadsDir: $DOWNLOADS_DIR"
log "InstallDir:   $INSTALL_DIR"
log "BackupDir:    $BACKUP_DIR"

DEST_DIR="$INSTALL_DIR/pwsh7"
PWSH_BIN="$DEST_DIR/pwsh"

# --- Step 1: telemetry and update check off BEFORE any pwsh starts --------
# PowerShell reads both only at startup (about_Telemetry,
# about_Update_Notifications): exported here for the version probe below and
# persisted in ~/.profile and ~/.bashrc for every later shell.
export POWERSHELL_TELEMETRY_OPTOUT=1
export POWERSHELL_UPDATECHECK=Off
for rc in "$HOME/.profile" "$HOME/.bashrc"; do
  [ -f "$rc" ] || touch "$rc"
  for line in 'export POWERSHELL_TELEMETRY_OPTOUT=1' 'export POWERSHELL_UPDATECHECK=Off'; do
    grep -qxF "$line" "$rc" 2>/dev/null || { printf '\n%s\n' "$line" >> "$rc"; log "Added '$line' to $rc"; }
  done
done

# --- Step 2: which PowerShell 7 version (PWSH__VERSION, pins.psd1) --------
# pins.psd1 is a PowerShell data file; its PwshLinux block is kept in a fixed
# line format (see the comment above it) so it can be read here:
# "<version> <url> <sha256>" per listed version.
pwsh_pins() {
  awk '
    /^[[:space:]]*PwshLinux[[:space:]]*=[[:space:]]*@\{/ { inside = 1; next }
    inside && /^  [A-Za-z]/ { inside = 0 }
    inside && match($0, /^[[:space:]]*'\''[^'\'']+'\''[[:space:]]*=[[:space:]]*@\{/) {
      v = $0; sub(/^[[:space:]]*'\''/, "", v); sub(/'\''.*/, "", v); url = ""; sha = ""
    }
    inside && /^[[:space:]]*Url[[:space:]]*=/ { url = $0; sub(/^[^'\'']*'\''/, "", url); sub(/'\''.*/, "", url) }
    inside && /^[[:space:]]*Sha256[[:space:]]*=/ {
      sha = $0; sub(/^[^'\'']*'\''/, "", sha); sub(/'\''.*/, "", sha)
      if (v != "" && url != "") print v, url, tolower(sha)
    }
  ' "$REPO_ROOT/pins.psd1"
}
PINS="$(pwsh_pins)"
if [ -z "$PINS" ]; then
  log "ERROR" "pins.psd1 has no readable PwshLinux entry (expected '<version>' = @{ / Url = '...' / Sha256 = '...' lines)"
  exit 1
fi
PWSH_PIN="$(get_config_value PWSH__VERSION | tr -d ' \t\r')"
if [ -z "$PWSH_PIN" ]; then
  PWSH_PIN="$(printf '%s\n' "$PINS" | awk '{print $1}' | sort -V | tail -n1)"
  log "PWSH__VERSION is empty - using the newest version listed in pins.psd1: $PWSH_PIN"
fi
PIN_LINE="$(printf '%s\n' "$PINS" | awk -v v="$PWSH_PIN" '$1 == v')"
if [ -z "$PIN_LINE" ]; then
  log "ERROR" "PWSH__VERSION=$PWSH_PIN has no verified download in pins.psd1 (listed: $(printf '%s\n' "$PINS" | awk '{print $1}' | paste -sd, -)). Add its Url and Sha256 there, or set PWSH__VERSION to a listed version."
  exit 1
fi
PIN_URL="$(printf '%s\n' "$PIN_LINE" | awk '{print $2}')"
PIN_SHA="$(printf '%s\n' "$PIN_LINE" | awk '{print $3}')"
log "PowerShell 7 pin: $PWSH_PIN (pins.psd1 PwshLinux)"

# The version a pwsh binary reports (empty when it does not run), bounded by
# a timeout so a broken copy cannot hang the prereq.
pwsh_version_of() {
  timeout 60 "$1" -NoProfile -NonInteractive -Command '$PSVersionTable.PSVersion.ToString()' 2>/dev/null | tr -d '\r' | head -n1
}

# Downloads the pinned tarball (<file>.partial, renamed only after the
# SHA-256 matches; a cached file with the right hash is reused), extracts it
# to <INSTALL_DIR>/pwsh7.new and swaps it in (the old one is moved to
# pwsh7.old-<time> and deleted).
install_pinned_pwsh() {
  local tar="$DOWNLOADS_DIR/$(basename "$PIN_URL")"
  mkdir -p "$DOWNLOADS_DIR"
  if [ -f "$tar" ] && [ "$(sha256sum "$tar" | awk '{print $1}')" = "$PIN_SHA" ]; then
    log "Using the cached, verified download $tar"
  else
    log "Downloading $PIN_URL (timeout 600s)"
    if ! curl -fsSL --max-time 600 "$PIN_URL" -o "$tar.partial"; then
      rm -f "$tar.partial"
      log "ERROR" "Timed out or failed downloading $PIN_URL (offline? behind a proxy/firewall?)"
      exit 1
    fi
    local actual
    actual="$(sha256sum "$tar.partial" | awk '{print $1}')"
    if [ "$actual" != "$PIN_SHA" ]; then
      rm -f "$tar.partial"
      log "ERROR" "SHA-256 mismatch for $PIN_URL (expected $PIN_SHA, got $actual) - the download was deleted, nothing was installed"
      exit 1
    fi
    mv -f "$tar.partial" "$tar"
    log "SHA-256 OK: $tar"
  fi
  local staging="$INSTALL_DIR/pwsh7.new"
  rm -rf "$staging"
  mkdir -p "$staging"
  log "Extracting to $staging"
  tar -xzf "$tar" -C "$staging"
  chmod +x "$staging/pwsh"
  if [ ! -x "$staging/pwsh" ]; then
    rm -rf "$staging"
    log "ERROR" "pwsh not found in $tar after extracting - archive layout may have changed"
    exit 1
  fi
  if [ -d "$DEST_DIR" ]; then
    local old="$INSTALL_DIR/pwsh7.old-$(date +%Y%m%d%H%M%S)"
    mv "$DEST_DIR" "$old"
    log "Moved the old PowerShell 7 to $old"
    rm -rf "$old"
  fi
  mv "$staging" "$DEST_DIR"
  log "PowerShell 7 installed in $DEST_DIR"
}

# --- Step 3: install or reuse PowerShell 7 --------------------------------
USE_OWN=1
EXISTING="$(command -v pwsh 2>/dev/null || true)"
if [ -n "$EXISTING" ] && [ "$(readlink -f "$EXISTING")" != "$(readlink -f "$PWSH_BIN" 2>/dev/null || echo "$PWSH_BIN")" ]; then
  # Installed some other way (apt, snap, packages.microsoft.com...): used as
  # it is, never replaced.
  FOUND="$(pwsh_version_of "$EXISTING")"
  if [ "$FOUND" = "$PWSH_PIN" ]; then
    log "OK   pwsh $FOUND at $EXISTING (installed outside this repo, at the pinned version)"
  else
    log "WARN" "pwsh ${FOUND:-?} at $EXISTING was installed outside this repo and is not the pinned PWSH__VERSION=$PWSH_PIN. It is used as it is; uninstall it and re-run prereq.sh to get the pinned portable copy."
  fi
  PWSH_BIN="$EXISTING"
  USE_OWN=0
elif [ -x "$PWSH_BIN" ]; then
  FOUND="$(pwsh_version_of "$PWSH_BIN")"
  if [ "$FOUND" = "$PWSH_PIN" ]; then
    log "OK   pwsh $FOUND at $PWSH_BIN"
  else
    log "pwsh at $PWSH_BIN is ${FOUND:-unknown}, the pin is $PWSH_PIN - replacing it"
    install_pinned_pwsh
  fi
else
  log "PowerShell 7 not found - installing $PWSH_PIN (portable tarball, no sudo)"
  install_pinned_pwsh
fi

# --- Step 4: put pwsh7 on PATH (current session + persisted) --------------
if [ "$USE_OWN" = 1 ]; then
  case ":$PATH:" in
    *":$DEST_DIR:"*) ;;
    *) export PATH="$PATH:$DEST_DIR" ;;
  esac
  for rc in "$HOME/.profile" "$HOME/.bashrc"; do
    [ -f "$rc" ] || touch "$rc"
    grep -qF "PATH=\"\$PATH:$DEST_DIR\"" "$rc" 2>/dev/null || { printf '\nexport PATH="$PATH:%s"\n' "$DEST_DIR" >> "$rc"; log "Added $DEST_DIR to PATH in $rc"; }
  done
fi

log "pwsh7 executable: $PWSH_BIN"
if ! PWSH_VERSION="$("$PWSH_BIN" -NoProfile -Command '$PSVersionTable.PSVersion.ToString()' 2>&1)"; then
  log "ERROR" "pwsh7 downloaded but failed to run. Output was: $PWSH_VERSION"
  cat >&2 <<EOF

This is usually a missing shared library on minimal distros (commonly
libicu). Try: sudo apt-get install -y libicu-dev  (or the libicuXX package
matching your distro), then re-run this script.
EOF
  exit 1
fi
log "pwsh7 version: $PWSH_VERSION (pin: $PWSH_PIN)"

# --- Step 5: next step (no hand-off: PATH changes only reach NEW terminals) -
log "Done. Open a NEW terminal, cd to $REPO_ROOT and run:"
log "  pwsh ./main.ps1         (interactive menu: pick the tools to install)"
log "  pwsh ./main.ps1 -All    (install everything, non-interactive)"
log "  pwsh ./main.ps1 -List   (list the available tools)"
