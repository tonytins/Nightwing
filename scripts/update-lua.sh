#!/usr/bin/env bash
# Vendors a Lua release, unmodified, into Sources/CLua/lua.
#
# Usage: scripts/update-lua.sh <version> <sha256>
#
# The checksum of each release is listed on https://www.lua.org/ftp/. Prints the vendored
# version on success, and changes nothing on failure.
set -euo pipefail

if [[ $# -ne 2 ]]; then
    echo "usage: scripts/update-lua.sh <version> <sha256>" >&2
    exit 2
fi
version="$1"
expected="$2"
if [[ ! "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "error: '$version' isn't a Lua version, such as 5.5.1" >&2
    exit 2
fi
if [[ ! "$expected" =~ ^[0-9a-f]{64}$ ]]; then
    echo "error: '$expected' isn't a SHA-256 checksum" >&2
    exit 2
fi

root="$(cd "$(dirname "$0")/.." && pwd)"
vendor="$root/Sources/CLua/lua"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

curl -fsSL "https://www.lua.org/ftp/lua-$version.tar.gz" -o "$work/lua.tar.gz"
if command -v sha256sum >/dev/null; then
    actual="$(sha256sum "$work/lua.tar.gz" | cut -d ' ' -f 1)"
else
    actual="$(shasum -a 256 "$work/lua.tar.gz" | cut -d ' ' -f 1)"
fi
if [[ "$actual" != "$expected" ]]; then
    echo "error: lua-$version.tar.gz has the checksum $actual, not $expected" >&2
    exit 1
fi

mkdir "$work/unpacked" "$work/staged"
tar -xzf "$work/lua.tar.gz" -C "$work/unpacked"
src="$work/unpacked/lua-$version/src"
if [[ ! -f "$src/lua.h" || ! -f "$src/lstrlib.c" ]]; then
    echo "error: Lua $version has no src/lua.h or src/lstrlib.c; the layout changed" >&2
    exit 1
fi
cp "$src"/*.c "$src"/*.h "$work/staged/"
# The interpreter and the compiler are programs with a main of their own.
rm "$work/staged/lua.c" "$work/staged/luac.c"

# Swap in the new copy only once it's complete.
rm -rf "$vendor"
mv "$work/staged" "$vendor"
printf '%s\n' "$version" > "$root/LUA_VERSION"
echo "$version"
