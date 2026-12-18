#!/usr/bin/env bash
# Headless Godot 4.3 export (Windows Desktop release exe + Android debug APK).
#
# Defaults target this machine (WSL + Windows Godot at D:\DB-tools\godot).
# Override with environment variables:
#   GODOT_BIN, PROJECT_DIR, OUT_DIR, STAGE_ROOT, JAVA_HOME_WIN,
#   WINDOWS_PRESET, ANDROID_PRESET, WINDOWS_OUTPUT, ANDROID_OUTPUT
#
# Usage:
#   tools/export/export.sh
#   PROJECT_DIR=/path/to/project tools/export/export.sh
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"

GODOT_BIN="${GODOT_BIN:-/mnt/d/DB-tools/godot/Godot_v4.3-stable_win64.exe/Godot_v4.3-stable_win64_console.exe}"
PROJECT_DIR="${PROJECT_DIR:-$SCRIPT_DIR/sample_project}"
OUT_DIR="${OUT_DIR:-$SCRIPT_DIR/build}"
STAGE_ROOT="${STAGE_ROOT:-/mnt/d/DB-tools/godot/export-staging}"
WINDOWS_PRESET="${WINDOWS_PRESET:-Windows Desktop}"
ANDROID_PRESET="${ANDROID_PRESET:-Android}"
WINDOWS_OUTPUT="${WINDOWS_OUTPUT:-ExportSample.exe}"
ANDROID_OUTPUT="${ANDROID_OUTPUT:-ExportSample.apk}"

IS_WSL=0
if grep -qi microsoft /proc/version 2>/dev/null; then
	IS_WSL=1
fi

if [[ ! -x "$GODOT_BIN" && ! -f "$GODOT_BIN" ]]; then
	echo "ERROR: Godot binary not found: $GODOT_BIN" >&2
	exit 1
fi
if [[ ! -f "$PROJECT_DIR/project.godot" ]]; then
	echo "ERROR: $PROJECT_DIR/project.godot not found" >&2
	exit 1
fi

ps_quote() {
	printf "%s" "$1" | sed "s/'/''/g"
}

# apksigner.bat needs JAVA_HOME in its environment. Godot reads the JDK path
# from its editor settings, so fall back to that value when JAVA_HOME is unset.
JAVA_HOME_WIN="${JAVA_HOME_WIN:-}"
if [[ -z "$JAVA_HOME_WIN" && "$GODOT_BIN" == *.exe && "$IS_WSL" == "1" ]]; then
	if command -v cmd.exe >/dev/null 2>&1; then
		win_appdata="$(cd /mnt/c 2>/dev/null && cmd.exe /c echo %APPDATA% 2>/dev/null | tr -d '\r')" || true
		settings=""
		if [[ -n "${win_appdata:-}" ]]; then
			settings="$(wslpath -u "$win_appdata")/Godot/editor_settings-4.3.tres"
		fi
		if [[ -n "$settings" && -f "$settings" ]]; then
			JAVA_HOME_WIN="$(grep -m1 '^export/android/java_sdk_path = ' "$settings" | sed -E 's/^[^"]*"([^"]*)".*/\1/')"
		fi
	fi
fi

run_godot() {
	if [[ "$GODOT_BIN" == *.exe && "$IS_WSL" == "1" ]]; then
		local ps_cmd godot_win
		godot_win="$(wslpath -w "$GODOT_BIN")"
		ps_cmd="\$env:JAVA_HOME='$(ps_quote "$JAVA_HOME_WIN")'; & '$(ps_quote "$godot_win")'"
		local arg
		for arg in "$@"; do
			ps_cmd+=" '$(ps_quote "$arg")'"
		done
		ps_cmd+="; exit \$LASTEXITCODE"
		( cd /mnt/d 2>/dev/null || cd /mnt/c 2>/dev/null || cd /; powershell.exe -NoProfile -Command "$ps_cmd" )
	else
		"$GODOT_BIN" "$@"
	fi
}

PROJECT_ABS="$(cd "$PROJECT_DIR" && pwd)"
mkdir -p "$OUT_DIR"
OUT_ABS="$(cd "$OUT_DIR" && pwd)"

is_mnt_path() {
	[[ "$1" == /mnt/[a-zA-Z]/* ]]
}

STAGE_DIR=""
STAGE_OUT=""
cleanup() {
	if [[ -n "$STAGE_DIR" && -d "$STAGE_DIR" ]]; then
		rm -rf -- "$STAGE_DIR"
	fi
}
trap cleanup EXIT

if [[ "$GODOT_BIN" == *.exe && "$IS_WSL" == "1" ]]; then
	# The Windows Godot process can only use Windows paths. Stage projects that
	# live on the WSL filesystem into STAGE_ROOT (usually D:\DB-tools\...).
	if is_mnt_path "$PROJECT_ABS"; then
		PROJECT_WIN="$(wslpath -w "$PROJECT_ABS")"
	else
		mkdir -p "$STAGE_ROOT"
		STAGE_DIR="$(mktemp -d "$STAGE_ROOT/run.XXXXXX")"
		mkdir -p "$STAGE_DIR/project"
		cp -a "$PROJECT_ABS/." "$STAGE_DIR/project/"
		PROJECT_WIN="$(wslpath -w "$STAGE_DIR/project")"
	fi
	if is_mnt_path "$OUT_ABS"; then
		OUT_WIN="$(wslpath -w "$OUT_ABS")"
		mkdir -p "$OUT_ABS/windows" "$OUT_ABS/android"
	else
		if [[ -z "$STAGE_DIR" ]]; then
			mkdir -p "$STAGE_ROOT"
			STAGE_DIR="$(mktemp -d "$STAGE_ROOT/run.XXXXXX")"
		fi
		STAGE_OUT="$STAGE_DIR/build"
		mkdir -p "$STAGE_OUT/windows" "$STAGE_OUT/android"
		OUT_WIN="$(wslpath -w "$STAGE_OUT")"
	fi
	PROJECT_ARG="$PROJECT_WIN"
	OUT_WIN_DIR="$OUT_WIN"
else
	PROJECT_ARG="$PROJECT_ABS"
	OUT_WIN_DIR="$OUT_ABS"
	mkdir -p "$OUT_ABS/windows" "$OUT_ABS/android"
fi

if [[ "$GODOT_BIN" == *.exe ]]; then
	WIN_EXPORT_PATH="${OUT_WIN_DIR}\\windows\\${WINDOWS_OUTPUT}"
	APK_EXPORT_PATH="${OUT_WIN_DIR}\\android\\${ANDROID_OUTPUT}"
else
	WIN_EXPORT_PATH="${OUT_WIN_DIR}/windows/${WINDOWS_OUTPUT}"
	APK_EXPORT_PATH="${OUT_WIN_DIR}/android/${ANDROID_OUTPUT}"
fi

echo "Godot         : $GODOT_BIN"
echo "Project       : $PROJECT_ABS"
echo "Output        : $OUT_ABS"
if [[ -n "$STAGE_OUT" ]]; then
	echo "Staging       : $STAGE_DIR"
fi
if [[ "$GODOT_BIN" == *.exe && "$IS_WSL" == "1" ]]; then
	echo "JAVA_HOME     : ${JAVA_HOME_WIN:-<unset; APK may be unsigned>}"
fi

echo "== Importing resources =="
run_godot --headless --path "$PROJECT_ARG" --import

echo "== Exporting Windows Desktop (release) =="
run_godot --headless --path "$PROJECT_ARG" --export-release "$WINDOWS_PRESET" "$WIN_EXPORT_PATH"
if [[ ! -s "$OUT_ABS/windows/$WINDOWS_OUTPUT" && -n "$STAGE_OUT" ]]; then
	cp -a "$STAGE_OUT/." "$OUT_ABS/"
fi

echo "== Exporting Android (debug) =="
run_godot --headless --path "$PROJECT_ARG" --export-debug "$ANDROID_PRESET" "$APK_EXPORT_PATH"
if [[ -n "$STAGE_OUT" ]]; then
	cp -a "$STAGE_OUT/." "$OUT_ABS/"
fi

if [[ ! -s "$OUT_ABS/windows/$WINDOWS_OUTPUT" ]]; then
	echo "ERROR: Windows export missing: $OUT_ABS/windows/$WINDOWS_OUTPUT" >&2
	exit 1
fi
if [[ ! -s "$OUT_ABS/android/$ANDROID_OUTPUT" ]]; then
	echo "ERROR: Android export missing: $OUT_ABS/android/$ANDROID_OUTPUT" >&2
	exit 1
fi

echo "== Exported artifacts =="
ls -la "$OUT_ABS/windows/$WINDOWS_OUTPUT" "$OUT_ABS/android/$ANDROID_OUTPUT"
