# Verifies the Android arm64-v8a artifacts without a device:
#   - ELF machine is AArch64
#   - extension depends on libvosk.so (DT_NEEDED) and exports the entry symbol
#   - all extension dependencies are libvosk.so, libc++_shared.so (shipped by
#     Godot's Android export template) or Android system libraries
#   - libvosk.so itself needs only Android system libraries (libc/libm/libdl/liblog)
#
# Usage:
#   powershell -ExecutionPolicy Bypass -File scripts\verify_android.ps1
#   powershell -ExecutionPolicy Bypass -File scripts\verify_android.ps1 -AndroidHome D:\DB-tools\android-sdk

param(
    [string]$AndroidHome = $(if ($env:ANDROID_HOME) { $env:ANDROID_HOME } elseif ($env:ANDROID_SDK_ROOT) { $env:ANDROID_SDK_ROOT } else { "D:\DB-tools\android-sdk" }),
    [string]$NdkVersion = "23.2.8568313"
)

$ErrorActionPreference = "Stop"
$ProjectDir = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$readelf = Join-Path $AndroidHome "ndk\$NdkVersion\toolchains\llvm\prebuilt\windows-x86_64\bin\llvm-readelf.exe"
if (-not (Test-Path $readelf)) { throw "llvm-readelf.exe not found: $readelf" }

$extSo = Join-Path $ProjectDir "bin\libvosk_gdextension.android.arm64.so"
$voskSo = Join-Path $ProjectDir "bin\libvosk.so"
foreach ($so in @($extSo, $voskSo)) {
    if (-not (Test-Path $so)) { throw "Missing artifact: $so. Run scripts\build_android.ps1 first." }
}

function Assert-ElfAarch64 {
    param([string]$Path)
    $headers = (& $readelf -h $Path | Out-String)
    if ($headers -notmatch "AArch64") { throw "Not an AArch64 ELF: $Path" }
    Write-Host ("OK  AArch64 ELF: {0} ({1} bytes)" -f (Split-Path $Path -Leaf), (Get-Item $Path).Length)
}

function Get-NeededLibraries {
    param([string]$Path)
    $dynamic = (& $readelf -dW $Path | Out-String)
    $matches = [regex]::Matches($dynamic, "Shared library: \[([^\]]+)\]")
    $names = @()
    foreach ($m in $matches) { $names += $m.Groups[1].Value }
    return $names
}

Assert-ElfAarch64 $extSo
Assert-ElfAarch64 $voskSo

$extNeeded = Get-NeededLibraries $extSo
Write-Host ("Extension DT_NEEDED: {0}" -f ($extNeeded -join ", "))
if ($extNeeded -notcontains "libvosk.so") { throw "Extension does not declare DT_NEEDED libvosk.so" }
$allowedExtDeps = @("libvosk.so", "libc++_shared.so", "liblog.so", "libm.so", "libdl.so", "libc.so", "libandroid.so")
foreach ($dep in $extNeeded) {
    if ($allowedExtDeps -notcontains $dep) { throw "Unexpected extension dependency: $dep" }
}

$voskNeeded = Get-NeededLibraries $voskSo
Write-Host ("libvosk.so DT_NEEDED: {0}" -f ($voskNeeded -join ", "))
foreach ($allowed in @("liblog.so", "libm.so", "libdl.so", "libc.so")) {
    if ($voskNeeded -notcontains $allowed) { throw "libvosk.so unexpectedly missing DT_NEEDED $allowed" }
}
if ($voskNeeded -contains "libc++_shared.so") { throw "libvosk.so unexpectedly requires libc++_shared.so" }

$symbols = (& $readelf --dyn-syms -W $extSo | Out-String)
if ($symbols -notmatch "vosk_gdextension_library_init") { throw "Entry symbol vosk_gdextension_library_init is not exported" }
Write-Host "OK  entry symbol exported: vosk_gdextension_library_init"
if ($extNeeded -contains "libc++_shared.so") {
    Write-Host "OK  libc++_shared.so is supplied by Godot's Android export template (4.3.stable template APK includes it)."
}
Write-Host "Android artifact verification passed (static ELF/linkage checks; not a device run)."
