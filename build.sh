#!/usr/bin/env bash
# Build/export script for Real_Engine (Godot 4.7).
#
# Usage:
#   ./build.sh              # export every preset (Linux + Windows)
#   ./build.sh linux        # Linux Release only
#   ./build.sh windows      # Windows Release only
#   ./build.sh all --debug  # use debug export templates
#
# Output goes to ./builds/ (already gitignored).

set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$PROJECT_DIR"

PRESET_LINUX="Linux Release"
PRESET_WINDOWS="Windows Release"

# ---------------------------------------------------------------- args
TARGETS=()
DEBUG_EXPORT=false

for arg in "$@"; do
  case "$arg" in
    linux)   TARGETS+=("linux") ;;
    windows) TARGETS+=("windows") ;;
    all)     TARGETS+=("linux" "windows") ;;
    --debug) DEBUG_EXPORT=true ;;
    -h|--help)
      sed -n '2,10p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
      exit 0
      ;;
    *)
      echo "Unknown argument: $arg (try --help)" >&2
      exit 2
      ;;
  esac
done

if [[ ${#TARGETS[@]} -eq 0 ]]; then
  TARGETS=("linux" "windows")
fi

# ---------------------------------------------------------------- godot
find_godot() {
  for candidate in "${GODOT:-}" godot4 godot godot4.7; do
    [[ -n "$candidate" ]] || continue
    if command -v "$candidate" >/dev/null 2>&1; then
      command -v "$candidate"
      return 0
    fi
  done
  return 1
}

if ! GODOT_BIN="$(find_godot)"; then
  echo "error: no Godot binary found. Install Godot 4.7 or set GODOT=/path/to/godot" >&2
  exit 1
fi

GODOT_VERSION="$("$GODOT_BIN" --version 2>/dev/null | head -n1)"
echo "==> Godot: $GODOT_BIN ($GODOT_VERSION)"

# ---------------------------------------------------------------- templates
# Export templates live in ~/.local/share/godot/export_templates/<version>/
TEMPLATE_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/godot/export_templates"
TEMPLATE_VERSION="$("$GODOT_BIN" --version 2>/dev/null | sed -E 's/^(.*\.[a-z]+)\..*/\1/' | head -n1)"
if [[ ! -d "$TEMPLATE_DIR/$TEMPLATE_VERSION" ]]; then
  echo "error: export templates for $TEMPLATE_VERSION not found." >&2
  echo "       Expected directory: $TEMPLATE_DIR/$TEMPLATE_VERSION" >&2
  echo "       Install via Editor > Editor > Manage Export Templates, or download" >&2
  echo "       https://github.com/godotengine/godot/releases (export_templates.tpz) and unpack" >&2
  echo "       so that linux_release.x86_64 / windows_release_x86_64.exe sit in that folder." >&2
  exit 1
fi

# ---------------------------------------------------------------- import
mkdir -p builds

echo "==> Importing resources (headless)"
"$GODOT_BIN" --headless --path "$PROJECT_DIR" --import >/dev/null 2>&1 || true

# ---------------------------------------------------------------- export
export_preset() {
  local preset="$1"
  local out_path

  out_path="$(awk -v p="\"$preset\"" '
    /^\[preset\.[0-9]+\]$/ { in_preset = 1; match_preset = 0; next }
    /^\[/ { in_preset = 0; next }
    in_preset && $0 ~ "^name=" p "$" { match_preset = 1; next }
    in_preset && match_preset && /^export_path=/ {
      sub(/^export_path="/, ""); sub(/"$/, ""); print; exit
    }
  ' export_presets.cfg)"

  if [[ -z "$out_path" ]]; then
    echo "error: preset '$preset' not found in export_presets.cfg" >&2
    return 1
  fi

  mkdir -p "$(dirname "$out_path")"
  echo "==> Exporting '$preset' -> $out_path"

  local -a flags=("--headless" "--path" "$PROJECT_DIR" "--export-release" "$preset" "$out_path")
  if [[ "$DEBUG_EXPORT" == true ]]; then
    flags=("--headless" "--path" "$PROJECT_DIR" "--export-debug" "$preset" "$out_path")
  fi

  "$GODOT_BIN" "${flags[@]}"

  if [[ -f "$out_path" ]]; then
    printf '    ok (%s)\n' "$(du -h "$out_path" | cut -f1)"
  else
    echo "error: export did not produce $out_path" >&2
    return 1
  fi
}

FAILED=()
for target in "${TARGETS[@]}"; do
  case "$target" in
    linux)   preset="$PRESET_LINUX" ;;
    windows) preset="$PRESET_WINDOWS" ;;
  esac
  export_preset "$preset" || FAILED+=("$preset")
done

echo
if [[ ${#FAILED[@]} -gt 0 ]]; then
  echo "Failed presets: ${FAILED[*]}" >&2
  exit 1
fi
echo "==> Build complete. Artifacts in $PROJECT_DIR/builds/"
ls -lh builds
