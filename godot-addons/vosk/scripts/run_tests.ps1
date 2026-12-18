# Runs the headless GDScript self-test in Godot 4.3.
#
# Usage:
#   powershell -ExecutionPolicy Bypass -File scripts\run_tests.ps1
#   powershell -ExecutionPolicy Bypass -File scripts\run_tests.ps1 -GodotExe "C:\path\to\Godot_v4.3-stable_win64_console.exe"

param(
    [string]$GodotExe = "D:\DB-tools\godot\Godot_v4.3-stable_win64.exe\Godot_v4.3-stable_win64_console.exe"
)

$ErrorActionPreference = "Stop"
$ProjectDir = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path

if (-not (Test-Path $GodotExe)) {
    throw "Godot 4.3 console executable not found: $GodotExe. Pass -GodotExe explicitly."
}
$modelDir = Join-Path $ProjectDir "models\vosk-model-small-en-us-0.15"
if (-not (Test-Path (Join-Path $modelDir "am\final.mdl"))) {
    throw "Model missing at $modelDir. Run scripts\fetch_deps.ps1 first."
}
if (-not (Test-Path (Join-Path $ProjectDir "bin\libvosk_gdextension.windows.x86_64.dll"))) {
    throw "Extension DLL missing. Run scripts\build_windows.ps1 first."
}

# Register the extension before the first editor scan so GDScript can resolve
# VoskModel/VoskRecognizer while resources are being imported.
$godotDir = Join-Path $ProjectDir ".godot"
New-Item -ItemType Directory -Force -Path $godotDir | Out-Null
$extensionList = Join-Path $godotDir "extension_list.cfg"
if (-not (Test-Path $extensionList)) {
    Set-Content -Path $extensionList -Value "res://vosk.gdextension" -Encoding ASCII
}

Write-Host "== Importing project (registers res://vosk.gdextension in .godot/extension_list.cfg) =="
& $GodotExe --headless --path $ProjectDir --import
if ($LASTEXITCODE -ne 0) {
    throw "Godot project import failed (exit code $LASTEXITCODE)."
}

Write-Host "== Running headless tests =="
& $GodotExe --headless --path $ProjectDir --script res://tests/run_tests.gd
$code = $LASTEXITCODE
if ($code -ne 0) {
    throw "Headless tests failed (exit code $code)."
}
Write-Host "Headless tests passed."
