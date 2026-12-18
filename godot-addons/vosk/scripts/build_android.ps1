# Builds the Android arm64-v8a GDExtension .so with the NDK bundled with the
# Android SDK (default: D:\DB-tools\android-sdk, NDK 23.2.8568313).
#
# Prerequisites:
#   - Android SDK with NDK 23.2.8568313 (toolchains/llvm/prebuilt/windows-x86_64)
#   - Python 3 with SCons:  python -m pip install scons
#   - Run scripts\fetch_deps.ps1 first.
#
# Usage:
#   powershell -ExecutionPolicy Bypass -File scripts\build_android.ps1
#   powershell -ExecutionPolicy Bypass -File scripts\build_android.ps1 -AndroidHome D:\DB-tools\android-sdk -ApiLevel 21
#
# Outputs:
#   bin\libvosk_gdextension.android.arm64.so
#   bin\libvosk.so   (Vosk C library, arm64-v8a, packaged via vosk.gdextension [dependencies])

param(
    [string]$Python = "python",
    [int]$Jobs = [Environment]::ProcessorCount,
    [string]$Target = "template_release",
    [string]$AndroidHome = $(if ($env:ANDROID_HOME) { $env:ANDROID_HOME } elseif ($env:ANDROID_SDK_ROOT) { $env:ANDROID_SDK_ROOT } else { "D:\DB-tools\android-sdk" }),
    [string]$NdkVersion = "23.2.8568313",
    [string]$ApiLevel = "21"
)

$ErrorActionPreference = "Stop"
$ProjectDir = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path

if (-not (Test-Path (Join-Path $ProjectDir "third_party\godot-cpp\SConstruct"))) {
    throw "third_party/godot-cpp missing. Run scripts\fetch_deps.ps1 first."
}
if (-not (Test-Path (Join-Path $ProjectDir "third_party\vosk\android\arm64-v8a\libvosk.so"))) {
    throw "third_party/vosk/android/arm64-v8a/libvosk.so missing. Run scripts\fetch_deps.ps1 first."
}
$ndkDir = Join-Path $AndroidHome "ndk\$NdkVersion"
if (-not (Test-Path (Join-Path $ndkDir "toolchains\llvm\prebuilt\windows-x86_64"))) {
    throw "NDK $NdkVersion not found under $AndroidHome\ndk. Install it or pass -AndroidHome / -NdkVersion."
}

$pythonExe = (Get-Command $Python -ErrorAction Stop).Source
$env:ANDROID_HOME = $AndroidHome

Write-Host "Android SDK  : $AndroidHome"
Write-Host "NDK          : $ndkDir"
Write-Host "Python       : $pythonExe"
Write-Host "Project      : $ProjectDir"

$cmdLine = 'cd /d "{0}" && "{1}" -m SCons platform=android target={2} arch=arm64 android_api_level={3} ANDROID_HOME="{4}" ndk_version={5} -j{6}' -f $ProjectDir, $pythonExe, $Target, $ApiLevel, $AndroidHome, $NdkVersion, $Jobs
& cmd.exe /c $cmdLine
if ($LASTEXITCODE -ne 0) {
    throw "Android build failed (SCons exit code $LASTEXITCODE)."
}

$binDir = Join-Path $ProjectDir "bin"
New-Item -ItemType Directory -Force -Path $binDir | Out-Null
$so = Join-Path $binDir "libvosk_gdextension.android.arm64.so"
if (-not (Test-Path $so)) {
    throw "Build finished but $so was not produced."
}
Copy-Item (Join-Path $ProjectDir "third_party\vosk\android\arm64-v8a\libvosk.so") (Join-Path $binDir "libvosk.so") -Force

Write-Host "Built: $so"
Get-ChildItem $binDir -Filter "*.so" | ForEach-Object {
    Write-Host ("  {0}  {1} bytes" -f $_.Name, $_.Length)
}
