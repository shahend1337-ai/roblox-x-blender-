#!/usr/bin/env bash
# check_luau.sh - type-check a Rojo project with Roblox globals.
#
# Usage: scripts/tools/check_luau.sh [project_dir]        (default: assets/rojo-template next to this script)
#
# Needs (in PATH or via env):
#   luau-lsp               https://github.com/JohnnyMorganz/luau-lsp/releases
#   LUAU_DEFS=<file>       Roblox global types, e.g. curl -L -o globalTypes.d.luau \
#                          https://raw.githubusercontent.com/JohnnyMorganz/luau-lsp/main/scripts/globalTypes.d.luau
# Sourcemap: uses `rojo sourcemap` if rojo is installed, else scripts/tools/gen_sourcemap.py.
# Plain `luau-analyze` knows nothing about Roblox (task, Instance, game...) and reports false errors,
# which is why luau-lsp + definitions is used.
# Exit: 0 clean, 1 findings, 2 missing tool/definitions.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJ="${1:-$HERE/../../assets/rojo-template}"
command -v luau-lsp >/dev/null 2>&1 || { echo "luau-lsp not found in PATH" >&2; exit 2; }
[ -n "${LUAU_DEFS:-}" ] && [ -f "$LUAU_DEFS" ] || { echo "set LUAU_DEFS to the Roblox globalTypes.d.luau path" >&2; exit 2; }
cd "$PROJ"
if command -v rojo >/dev/null 2>&1; then
  rojo sourcemap default.project.json -o sourcemap.json >/dev/null
else
  python3 "$HERE/gen_sourcemap.py" . >/dev/null
fi
OUT="$(luau-lsp analyze --definitions="$LUAU_DEFS" --sourcemap=sourcemap.json src 2>&1 | grep -v -e '^\[INFO\]' -e '^\[WARN\]')"
if [ -z "$OUT" ]; then echo "luau-lsp: clean"; exit 0; fi
echo "$OUT"; exit 1
