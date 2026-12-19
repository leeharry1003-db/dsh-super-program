# Builds the Windows x86_64 GDExtension DLL with MSVC + SCons.
#
# Prerequisites:
#   - Visual Studio Build Tools (VS2019 BuildTools or VS2022 with MSVC + Windows SDK)
#   - Python 3 with SCons:  python -m pip install scons
#   - Run scripts\fetch_deps.ps1 first.
#
# Usage:
#   powershell -ExecutionPolicy Bypass -File scripts\build_windows.ps1
#   powershell -ExecutionPolicy Bypass -File scripts\build_windows.ps1 -Jobs 8
#
# Outputs:
#   bin\libvosk_gdextension.windows.x86_64.dll
#   bin\libvosk.dll, libgcc_s_seh-1.dll, libstdc++-6.dll, libwinpthread-1.dll

param(
    [string]$Python = "python",
    [int]$Jobs = [Environment]::ProcessorCount,
    [string]$Target = "template_release",
    [string]$Vcvars = $env:VOSK_VCVARS
)

$ErrorActionPreference = "Stop"
$ProjectDir = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path

function Find-Vcvars64 {
    param([string]$Override)
    if ($Override) {
        if (-not (Test-Path $Override)) { throw "VOSK_VCVARS not found: $Override" }
        return $Override
    }
    $candidates = @(
        "C:\Program Files (x86)\Microsoft Visual Studio\2019\BuildTools\VC\Auxiliary\Build\vcvars64.bat",
        "C:\Program Files\Microsoft Visual Studio\2022\BuildTools\VC\Auxiliary\Build\vcvars64.bat",
        "C:\Program Files\Microsoft Visual Studio\2022\Community\VC\Auxiliary\Build\vcvars64.bat",
        "C:\Program Files\Microsoft Visual Studio\2022\Professional\VC\Auxiliary\Build\vcvars64.bat",
        "C:\Program Files\Microsoft Visual Studio\2022\Enterprise\VC\Auxiliary\Build\vcvars64.bat"
    )
    $vswhere = Join-Path ${env:ProgramFiles(x86)} "Microsoft Visual Studio\Installer\vswhere.exe"
    if (Test-Path $vswhere) {
        $installs = & $vswhere -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
        foreach ($install in $installs) {
            $candidates += (Join-Path $install "VC\Auxiliary\Build\vcvars64.bat")
        }
    }
    foreach ($c in $candidates) {
        if ($c -and (Test-Path $c)) { return $c }
    }
    throw "vcvars64.bat not found. Install Visual Studio Build Tools with the C++ x64 toolset or set VOSK_VCVARS."
}

$vcvars = Find-Vcvars64 -Override $Vcvars
$pythonExe = (Get-Command $Python -ErrorAction Stop).Source

if (-not (Test-Path (Join-Path $ProjectDir "third_party\godot-cpp\SConstruct"))) {
    throw "third_party/godot-cpp missing. Run scripts\fetch_deps.ps1 first."
}
foreach ($f in @("libvosk.lib", "libvosk.dll", "libgcc_s_seh-1.dll", "libstdc++-6.dll", "libwinpthread-1.dll", "vosk_api.h")) {
    if (-not (Test-Path (Join-Path $ProjectDir "third_party\vosk\win64\$f"))) {
        throw "third_party/vosk/win64/$f missing. Run scripts\fetch_deps.ps1 first."
    }
}

Write-Host "Compiler env : $vcvars"
Write-Host "Python       : $pythonExe"
Write-Host "Project      : $ProjectDir"

$cmdLine = 'call "{0}" >nul && cd /d "{1}" && "{2}" -m SCons platform=windows target={3} arch=x86_64 -j{4}' -f $vcvars, $ProjectDir, $pythonExe, $Target, $Jobs
& cmd.exe /c $cmdLine
if ($LASTEXITCODE -ne 0) {
    throw "Windows build failed (SCons exit code $LASTEXITCODE)."
}

$binDir = Join-Path $ProjectDir "bin"
New-Item -ItemType Directory -Force -Path $binDir | Out-Null
$dll = Join-Path $binDir "libvosk_gdextension.windows.x86_64.dll"
if (-not (Test-Path $dll)) {
    throw "Build finished but $dll was not produced."
}
foreach ($f in @("libvosk.dll", "libgcc_s_seh-1.dll", "libstdc++-6.dll", "libwinpthread-1.dll")) {
    Copy-Item (Join-Path $ProjectDir "third_party\vosk\win64\$f") (Join-Path $binDir $f) -Force
}

Write-Host "Built: $dll"
Get-ChildItem $binDir -Filter "*.dll" | ForEach-Object {
    Write-Host ("  {0}  {1} bytes" -f $_.Name, $_.Length)
}
