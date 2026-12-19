# Fetches the third-party dependencies for the Vosk GDExtension.
#
# Sources (all public, pinned by commit/tag and checked against SHA256):
#   - godot-cpp 4.3 branch commit d5cc777a89d899665fb61f1650ef0dc0cf6488c4:
#       https://github.com/godotengine/godot-cpp/archive/d5cc777a89d899665fb61f1650ef0dc0cf6488c4.zip
#   - Vosk C API 0.3.45, Windows x86_64:
#       https://github.com/alphacep/vosk-api/releases/download/v0.3.45/vosk-win64-0.3.45.zip
#   - Vosk C API 0.3.45, Android arm64-v8a (.so is inside the Android archive):
#       https://github.com/alphacep/vosk-api/releases/download/v0.3.45/vosk-android-0.3.45.zip
#   - Model vosk-model-small-en-us-0.15 (~39 MB zip, ~65 MB extracted):
#       https://alphacephei.com/vosk/models/vosk-model-small-en-us-0.15.zip
#
# Usage:
#   powershell -ExecutionPolicy Bypass -File scripts\fetch_deps.ps1
#   powershell -ExecutionPolicy Bypass -File scripts\fetch_deps.ps1 -Force
#   powershell -ExecutionPolicy Bypass -File scripts\fetch_deps.ps1 -SkipModel

param(
    [switch]$Force,
    [switch]$SkipModel
)

$ErrorActionPreference = "Stop"

$ProjectDir = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$ThirdParty = Join-Path $ProjectDir "third_party"
$Downloads = Join-Path $ThirdParty "_downloads"
$VoskRoot = Join-Path $ThirdParty "vosk"
$ModelRoot = Join-Path $ProjectDir "models"

$VoskVersion = "0.3.45"
$VoskWinUrl = "https://github.com/alphacep/vosk-api/releases/download/v$VoskVersion/vosk-win64-$VoskVersion.zip"
$VoskWinSha = "f1dcc9cca460630f81ea8f71794f69c80bed6556d2a4e6237b5785e1d2dff34b"
$VoskAndroidUrl = "https://github.com/alphacep/vosk-api/releases/download/v$VoskVersion/vosk-android-$VoskVersion.zip"
$VoskAndroidSha = "c5a59838f98c052b7e295f9c2aae45f68ab279e376ae8f49f18ab918448ec33a"
$ModelUrl = "https://alphacephei.com/vosk/models/vosk-model-small-en-us-0.15.zip"
$ModelSha = "30f26242c4eb449f948e42cb302dd7a686cb29a3423a8367f99ff41780942498"
$GodotCppCommit = "d5cc777a89d899665fb61f1650ef0dc0cf6488c4"
$GodotCppZipUrl = "https://github.com/godotengine/godot-cpp/archive/$GodotCppCommit.zip"
$GodotCppSha = "87c0975c337dbfed4c9832d652578ed07628095ab83485f132451339c83eceff"

New-Item -ItemType Directory -Force -Path $Downloads | Out-Null
New-Item -ItemType Directory -Force -Path $ModelRoot | Out-Null
# Hide downloaded dependencies/model from Godot's editor filesystem scan.
Set-Content -Path (Join-Path $ThirdParty ".gdignore") -Value "" -Encoding ASCII
Set-Content -Path (Join-Path $ModelRoot ".gdignore") -Value "" -Encoding ASCII

function Get-CheckedDownload {
    param([string]$Url, [string]$Dest, [string]$ExpectedSha256)

    if ((Test-Path $Dest) -and (-not $Force)) {
        $existing = (Get-FileHash -Algorithm SHA256 -Path $Dest).Hash.ToLowerInvariant()
        if ($existing -eq $ExpectedSha256) {
            Write-Host "  cached: $Dest"
            return
        }
    }

    New-Item -ItemType Directory -Force -Path (Split-Path $Dest) | Out-Null
    for ($attempt = 1; $attempt -le 4; $attempt++) {
        try {
            Write-Host "  downloading ($attempt/4): $Url"
            if (Get-Command curl.exe -ErrorAction SilentlyContinue) {
                & curl.exe -fL --retry 2 --connect-timeout 30 --max-time 1800 -o $Dest $Url
                if ($LASTEXITCODE -ne 0) { throw "curl.exe exited with code $LASTEXITCODE" }
            } else {
                [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
                Invoke-WebRequest -Uri $Url -OutFile $Dest -UseBasicParsing
            }
            $actual = (Get-FileHash -Algorithm SHA256 -Path $Dest).Hash.ToLowerInvariant()
            if ($actual -ne $ExpectedSha256) {
                throw "SHA256 mismatch (expected $ExpectedSha256, got $actual)"
            }
            return
        } catch {
            Write-Warning "Download attempt $attempt failed: $_"
            if (Test-Path $Dest) { Remove-Item -Force $Dest -ErrorAction SilentlyContinue }
            if ($attempt -eq 4) { throw }
            Start-Sleep -Seconds (2 * $attempt)
        }
    }
}

function Expand-ZipTo {
    param([string]$Zip, [string]$Dest, [switch]$Clean)
    if ($Clean -and (Test-Path $Dest)) { Remove-Item -Recurse -Force $Dest }
    New-Item -ItemType Directory -Force -Path $Dest | Out-Null
    if (Get-Command tar.exe -ErrorAction SilentlyContinue) {
        & tar.exe -xf $Zip -C $Dest
        if ($LASTEXITCODE -ne 0) { throw "tar.exe failed to extract $Zip" }
    } else {
        Expand-Archive -Path $Zip -DestinationPath $Dest -Force
    }
}

Write-Host "== godot-cpp 4.3 ($GodotCppCommit) =="
$GodotCppDir = Join-Path $ThirdParty "godot-cpp"
if ($Force -or -not (Test-Path (Join-Path $GodotCppDir "SConstruct"))) {
    if (Test-Path $GodotCppDir) { Remove-Item -Recurse -Force $GodotCppDir }
    New-Item -ItemType Directory -Force -Path $ThirdParty | Out-Null
    $zip = Join-Path $Downloads "godot-cpp-$GodotCppCommit.zip"
    Get-CheckedDownload -Url $GodotCppZipUrl -Dest $zip -ExpectedSha256 $GodotCppSha
    $tmp = Join-Path $ThirdParty "_godot_cpp_tmp"
    Expand-ZipTo -Zip $zip -Dest $tmp -Clean
    Move-Item (Join-Path $tmp "godot-cpp-$GodotCppCommit") $GodotCppDir
    Remove-Item -Recurse -Force $tmp
} else {
    Write-Host "  already present: $GodotCppDir"
}

Write-Host "== Vosk C API $VoskVersion (Windows x86_64 + Android arm64-v8a) =="
$winZip = Join-Path $Downloads "vosk-win64-$VoskVersion.zip"
$androidZip = Join-Path $Downloads "vosk-android-$VoskVersion.zip"
Get-CheckedDownload -Url $VoskWinUrl -Dest $winZip -ExpectedSha256 $VoskWinSha
Get-CheckedDownload -Url $VoskAndroidUrl -Dest $androidZip -ExpectedSha256 $VoskAndroidSha

$winTmp = Join-Path $ThirdParty "_vosk_win_tmp"
Expand-ZipTo -Zip $winZip -Dest $winTmp -Clean
$winDir = Join-Path $VoskRoot "win64"
if (Test-Path $winDir) { Remove-Item -Recurse -Force $winDir }
New-Item -ItemType Directory -Force -Path $winDir | Out-Null
Get-ChildItem (Join-Path $winTmp "vosk-win64-$VoskVersion") | ForEach-Object {
    Copy-Item $_.FullName (Join-Path $winDir $_.Name) -Recurse -Force
}
Remove-Item -Recurse -Force $winTmp

$androidDir = Join-Path $VoskRoot "android"
Expand-ZipTo -Zip $androidZip -Dest $androidDir -Clean
Get-ChildItem $androidDir | Where-Object { $_.Name -ne "arm64-v8a" } | ForEach-Object {
    if ($_.Name -ne "vosk_api.h") { Remove-Item -Recurse -Force $_.FullName }
}

$includeDir = Join-Path $VoskRoot "include"
New-Item -ItemType Directory -Force -Path $includeDir | Out-Null
Copy-Item (Join-Path $winDir "vosk_api.h") (Join-Path $includeDir "vosk_api.h") -Force

Write-Host "  Windows libs : $winDir"
Write-Host "  Android libs : $(Join-Path $androidDir 'arm64-v8a')"
Write-Host "  Header       : $(Join-Path $includeDir 'vosk_api.h')"

if (-not $SkipModel) {
    Write-Host "== vosk-model-small-en-us-0.15 =="
    $modelDir = Join-Path $ModelRoot "vosk-model-small-en-us-0.15"
    $modelMarker = Join-Path $modelDir "am\final.mdl"
    if ($Force -or -not (Test-Path $modelMarker)) {
        $modelZip = Join-Path $Downloads "vosk-model-small-en-us-0.15.zip"
        Get-CheckedDownload -Url $ModelUrl -Dest $modelZip -ExpectedSha256 $ModelSha
        New-Item -ItemType Directory -Force -Path $ModelRoot | Out-Null
        # Only replace the model directory itself; keep models/.gdignore (tracked).
        if (Test-Path $modelDir) { Remove-Item -Recurse -Force $modelDir }
        Expand-ZipTo -Zip $modelZip -Dest $ModelRoot
        Set-Content -Path (Join-Path $ModelRoot ".gdignore") -Value "" -Encoding ASCII
        if (-not (Test-Path $modelMarker)) { throw "Model extraction failed: $modelMarker missing" }
    } else {
        Write-Host "  already present: $modelDir"
    }
    Write-Host "  Model        : $modelDir"
}

Write-Host "Dependencies are ready."
