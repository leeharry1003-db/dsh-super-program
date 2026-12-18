#!/usr/bin/env bash
# Install the official Godot 4.3 export templates for the Windows Godot build
# (also works with a native Linux Godot install when not running under WSL).
#
# Usage (WSL):
#   tools/export/install_templates.sh
#   TEMPLATE_DIR=/path/to/export_templates/4.3.stable tools/export/install_templates.sh
set -euo pipefail

VERSION="4.3.stable"
TPZ_URL="${TPZ_URL:-https://github.com/godotengine/godot/releases/download/4.3-stable/Godot_v4.3-stable_export_templates.tpz}"
TPZ_SHA256="${TPZ_SHA256:-f5f10dbaf56a7908349e64b94ea8c2c93c2cc11fb1014c9565b68a2bb437b922}"
CACHE_DIR="${CACHE_DIR:-$HOME/.cache/godot}"
TPZ_PATH="${TPZ_PATH:-$CACHE_DIR/Godot_v4.3-stable_export_templates.tpz}"

if [[ -z "${TEMPLATE_DIR:-}" ]]; then
	# WSL: write to the Windows Godot data directory (%APPDATA%\Godot\...).
	if [[ -d /mnt/c/Windows ]] && command -v cmd.exe >/dev/null 2>&1; then
		win_appdata="$(cd /mnt/c && cmd.exe /c echo %APPDATA% 2>/dev/null | tr -d '\r')" || true
		if [[ -n "${win_appdata:-}" ]]; then
			TEMPLATE_DIR="$(wslpath -u "$win_appdata")/Godot/export_templates/$VERSION"
		fi
	fi
fi
TEMPLATE_DIR="${TEMPLATE_DIR:-$HOME/.local/share/godot/export_templates/$VERSION}"

echo "Template archive : $TPZ_PATH"
echo "Template target  : $TEMPLATE_DIR"

if [[ ! -s "$TPZ_PATH" ]]; then
	mkdir -p "$(dirname "$TPZ_PATH")"
	echo "Downloading export templates (resumable)..."
	curl -fL -C - --retry 10 --retry-all-errors --retry-delay 3 --connect-timeout 30 \
		-o "$TPZ_PATH" "$TPZ_URL"
fi

echo "Verifying archive SHA-256..."
echo "$TPZ_SHA256  $TPZ_PATH" | sha256sum -c -

mkdir -p "$TEMPLATE_DIR"
if command -v python3 >/dev/null 2>&1; then
	python3 - "$TPZ_PATH" "$TEMPLATE_DIR" <<'PY'
import os
import shutil
import sys
import zipfile

archive, target = sys.argv[1], sys.argv[2]
with zipfile.ZipFile(archive) as z:
    bad = z.testzip()
    if bad:
        raise SystemExit(f"corrupt archive entry: {bad}")
    entries = [n for n in z.namelist() if n.startswith("templates/") and not n.endswith("/")]
    if not entries:
        raise SystemExit("no templates/ entries found in archive")
    for name in entries:
        dest = os.path.join(target, os.path.basename(name))
        with z.open(name) as src, open(dest, "wb") as dst:
            shutil.copyfileobj(src, dst, 1024 * 1024)
    print(f"extracted {len(entries)} template files")
PY
elif command -v unzip >/dev/null 2>&1; then
	tmp="$(mktemp -d)"
	trap 'rm -rf -- "$tmp"' EXIT
	unzip -q "$TPZ_PATH" -d "$tmp"
	cp -a "$tmp/templates/." "$TEMPLATE_DIR/"
	echo "extracted templates with unzip"
else
	echo "ERROR: python3 or unzip is required to extract $TPZ_PATH" >&2
	exit 1
fi

required=(
	version.txt
	android_debug.apk
	android_release.apk
	windows_debug_x86_64.exe
	windows_release_x86_64.exe
)
for file in "${required[@]}"; do
	if [[ ! -s "$TEMPLATE_DIR/$file" ]]; then
		echo "ERROR: missing template $TEMPLATE_DIR/$file" >&2
		exit 1
	fi
done

installed_version="$(tr -d '\r\n' < "$TEMPLATE_DIR/version.txt")"
if [[ "$installed_version" != "$VERSION" ]]; then
	echo "ERROR: version.txt says '$installed_version', expected '$VERSION'" >&2
	exit 1
fi

echo "OK: Godot $installed_version export templates installed:"
ls -la "$TEMPLATE_DIR/version.txt" \
	"$TEMPLATE_DIR/android_debug.apk" \
	"$TEMPLATE_DIR/android_release.apk" \
	"$TEMPLATE_DIR/windows_debug_x86_64.exe" \
	"$TEMPLATE_DIR/windows_release_x86_64.exe"
