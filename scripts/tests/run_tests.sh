#!/usr/bin/env bash
# run_tests.sh - run the offline Luau logic tests (Signal, Janitor, RateLimiter).
# Requires the stock `luau` CLI in PATH (https://github.com/luau-lang/luau/releases).
# The libs call task.spawn/task.cancel, which only exist inside Roblox, so each module is copied
# to a temp dir with a small local `task` shim prepended (the original files are untouched).
set -eu
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LIB="$HERE/../../assets/rojo-template/src/shared/Lib"
command -v luau >/dev/null 2>&1 || { echo "luau CLI not found in PATH" >&2; exit 2; }
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/lib"
SHIM='local task = {
	spawn = function(fn, ...)
		local co = if type(fn) == "thread" then fn else coroutine.create(fn)
		local ok, err = coroutine.resume(co, ...)
		if not ok then error(err, 0) end
		return co
	end,
	cancel = function(co) coroutine.close(co) end,
	wait = function(t) return t or 0 end,
}'
for f in Signal Janitor RateLimiter; do
  { echo "--!nocheck"; echo "$SHIM"; grep -v '^--!strict' "$LIB/$f.luau"; } > "$TMP/lib/$f.luau"
done
cp "$HERE/test_lib.luau" "$TMP/test_lib.luau"
( cd "$TMP" && luau test_lib.luau )
