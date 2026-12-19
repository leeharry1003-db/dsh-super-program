# Install the official Godot 4.3 export templates for the Windows Godot build.
#
# Usage (PowerShell):
#   tools\export\install_templates.ps1
#   tools\export\install_templates.ps1 -ArchivePath D:\path\to\templates.tpz
#   tools\export\install_templates.ps1 -TemplateRoot D:\temp\templates
param(
    [string]$ArchivePath = "",
    [string]$CacheDir = (Join-Path $env:USERPROFILE ".cache\godot"),
    [string]$TemplateRoot = (Join-Path $env:APPDATA "Godot\export_templates\4.3.stable"),
    [string]$Url = "https://github.com/godotengine/godot/releases/download/4.3-stable/Godot_v4.3-stable_export_templates.tpz",
    [string]$ExpectedSha256 = "f5f10dbaf56a7908349e64b94ea8c2c93c2cc11fb1014c9565b68a2bb437b922"
)

$ErrorActionPreference = "Stop"
$Version = "4.3.stable"

if (-not $ArchivePath) {
    $ArchivePath = Join-Path $CacheDir "Godot_v4.3-stable_export_templates.tpz"
}
if (-not (Test-Path -LiteralPath $ArchivePath -PathType Leaf) -or (Get-Item -LiteralPath $ArchivePath).Length -eq 0) {
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $ArchivePath) | Out-Null
    $curl = Get-Command "curl.exe" -ErrorAction SilentlyContinue
    if (-not $curl) {
        throw "curl.exe was not found; download $Url to $ArchivePath manually and pass -ArchivePath."
    }
    Write-Host "Downloading export templates (resumable): $Url"
    & $curl.Source -fL -C - --retry 10 --retry-all-errors --retry-delay 3 --connect-timeout 30 -o $ArchivePath $Url
    if ($LASTEXITCODE -ne 0) {
        throw "Template download failed with exit code $LASTEXITCODE."
    }
}

Write-Host "Verifying archive SHA-256..."
$actual = (Get-FileHash -LiteralPath $ArchivePath -Algorithm SHA256).Hash.ToLowerInvariant()
if ($actual -ne $ExpectedSha256.ToLowerInvariant()) {
    throw "SHA-256 mismatch for $ArchivePath (got $actual, expected $ExpectedSha256)."
}

Write-Host "Extracting templates to $TemplateRoot"
New-Item -ItemType Directory -Force -Path $TemplateRoot | Out-Null
Add-Type -AssemblyName System.IO.Compression.FileSystem
$zip = [System.IO.Compression.ZipFile]::OpenRead((Resolve-Path -LiteralPath $ArchivePath).Path)
try {
    $count = 0
    foreach ($entry in $zip.Entries) {
        if ($entry.FullName.StartsWith("templates/") -and $entry.Length -gt 0) {
            $dest = Join-Path $TemplateRoot $entry.Name
            [System.IO.Compression.ZipFileExtensions]::ExtractToFile($entry, $dest, $true)
            $count++
        }
    }
    if ($count -eq 0) {
        throw "No templates/ entries found in $ArchivePath."
    }
} finally {
    $zip.Dispose()
}

$required = @(
    "version.txt",
    "android_debug.apk",
    "android_release.apk",
    "windows_debug_x86_64.exe",
    "windows_release_x86_64.exe"
)
foreach ($file in $required) {
    $path = Join-Path $TemplateRoot $file
    if (-not (Test-Path -LiteralPath $path -PathType Leaf) -or (Get-Item -LiteralPath $path).Length -eq 0) {
        throw "Missing template $path"
    }
}
$installedVersion = (Get-Content -LiteralPath (Join-Path $TemplateRoot "version.txt") -Raw).Trim()
if ($installedVersion -ne $Version) {
    throw "version.txt says '$installedVersion', expected '$Version'."
}

Write-Host "OK: Godot $installedVersion export templates installed ($count files) in $TemplateRoot"
Get-Item -LiteralPath (Join-Path $TemplateRoot "android_debug.apk"),
    (Join-Path $TemplateRoot "android_release.apk"),
    (Join-Path $TemplateRoot "windows_debug_x86_64.exe"),
    (Join-Path $TemplateRoot "windows_release_x86_64.exe") |
    Select-Object Name, Length, LastWriteTime
