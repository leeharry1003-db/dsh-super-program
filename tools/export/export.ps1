# Headless Godot 4.3 export (Windows Desktop release exe + Android debug APK).
#
# Usage (PowerShell):
#   tools\export\export.ps1
#   tools\export\export.ps1 -ProjectDir D:\path\to\project -OutDir D:\path\to\build
#   tools\export\export.ps1 -Godot D:\path\to\Godot_v4.3-stable_win64_console.exe
param(
    [string]$Godot = "D:\DB-tools\godot\Godot_v4.3-stable_win64.exe\Godot_v4.3-stable_win64_console.exe",
    [string]$ProjectDir = (Join-Path $PSScriptRoot "sample_project"),
    [string]$OutDir = (Join-Path $PSScriptRoot "build"),
    [string]$WindowsPreset = "Windows Desktop",
    [string]$AndroidPreset = "Android",
    [string]$WindowsOutput = "ExportSample.exe",
    [string]$AndroidOutput = "ExportSample.apk",
    [string]$JavaHome = ""
)

$ErrorActionPreference = "Stop"

if (-not (Test-Path -LiteralPath $Godot -PathType Leaf)) {
    throw "Godot binary not found: $Godot"
}
if (-not (Test-Path -LiteralPath (Join-Path $ProjectDir "project.godot") -PathType Leaf)) {
    throw "Godot project not found: $ProjectDir\project.godot"
}

# apksigner.bat needs JAVA_HOME. Fall back to the JDK path stored in the
# Godot 4.3 editor settings when the environment variable is not set.
if ($JavaHome) {
    $env:JAVA_HOME = $JavaHome
} elseif (-not $env:JAVA_HOME) {
    $settings = Join-Path $env:APPDATA "Godot\editor_settings-4.3.tres"
    if (Test-Path -LiteralPath $settings -PathType Leaf) {
        $match = Select-String -LiteralPath $settings -Pattern '^export/android/java_sdk_path = "(.+)"$' |
            Select-Object -First 1
        if ($match) {
            $env:JAVA_HOME = $match.Matches[0].Groups[1].Value
        }
    }
}

$ProjectFull = (Resolve-Path -LiteralPath $ProjectDir).Path
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$OutFull = (Resolve-Path -LiteralPath $OutDir).Path
$WindowsDir = Join-Path $OutFull "windows"
$AndroidDir = Join-Path $OutFull "android"
New-Item -ItemType Directory -Force -Path $WindowsDir, $AndroidDir | Out-Null
$WindowsPath = Join-Path $WindowsDir $WindowsOutput
$AndroidPath = Join-Path $AndroidDir $AndroidOutput

Write-Host "Godot   : $Godot"
Write-Host "Project : $ProjectFull"
Write-Host "Output  : $OutFull"
if ($env:JAVA_HOME) {
    Write-Host "JAVA_HOME: $($env:JAVA_HOME)"
} else {
    Write-Warning "JAVA_HOME is not set; apksigner may fail and leave the APK unsigned."
}

Write-Host "== Importing resources =="
& $Godot --headless --path $ProjectFull --import
if ($LASTEXITCODE -ne 0) {
    throw "Godot import failed with exit code $LASTEXITCODE."
}

Write-Host "== Exporting Windows Desktop (release) =="
& $Godot --headless --path $ProjectFull --export-release $WindowsPreset $WindowsPath
if ($LASTEXITCODE -ne 0) {
    throw "Windows export failed with exit code $LASTEXITCODE."
}

Write-Host "== Exporting Android (debug) =="
& $Godot --headless --path $ProjectFull --export-debug $AndroidPreset $AndroidPath
if ($LASTEXITCODE -ne 0) {
    throw "Android export failed with exit code $LASTEXITCODE."
}

foreach ($file in @($WindowsPath, $AndroidPath)) {
    $item = Get-Item -LiteralPath $file -ErrorAction SilentlyContinue
    if (-not $item -or $item.Length -eq 0) {
        throw "Export missing: $file"
    }
}

Write-Host "== Exported artifacts =="
Get-Item -LiteralPath $WindowsPath, $AndroidPath | Select-Object FullName, Length, LastWriteTime
