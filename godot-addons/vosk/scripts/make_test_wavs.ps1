# Regenerates the headless-test WAV fixtures with the built-in Windows English
# SAPI voice (Microsoft Zira Desktop, fallback: default voice).
# Output is 16000 Hz, mono, 16-bit PCM - exactly what the recognizer expects.
#
# Usage:
#   powershell -ExecutionPolicy Bypass -File scripts\make_test_wavs.ps1

$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Speech

$ProjectDir = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$FixturesDir = Join-Path $ProjectDir "tests\fixtures"
New-Item -ItemType Directory -Force -Path $FixturesDir | Out-Null

$fixtures = @(
    @{ File = "free_good_morning.wav"; Text = "Good morning, what can I get for you" },
    @{ File = "target_oat_milk.wav"; Text = "Would you like that with oat milk" },
    @{ File = "target_latte.wav"; Text = "I would like a large latte please" },
    @{ File = "unrelated_weather.wav"; Text = "Purple elephants dance under the bright moon" }
)

foreach ($fixture in $fixtures) {
    $synth = New-Object System.Speech.Synthesis.SpeechSynthesizer
    try {
        $voice = $synth.GetInstalledVoices() | Where-Object { $_.VoiceInfo.Name -eq "Microsoft Zira Desktop" } | Select-Object -First 1
        if ($voice) {
            $synth.SelectVoice("Microsoft Zira Desktop")
        } else {
            $en = $synth.GetInstalledVoices() | Where-Object { $_.VoiceInfo.Culture.Name -like "en-*" } | Select-Object -First 1
            if ($en) { $synth.SelectVoice($en.VoiceInfo.Name) }
        }
        $fmt = New-Object System.Speech.AudioFormat.SpeechAudioFormatInfo(
            16000,
            [System.Speech.AudioFormat.AudioBitsPerSample]::Sixteen,
            [System.Speech.AudioFormat.AudioChannel]::Mono)
        $outPath = Join-Path $FixturesDir $fixture.File
        $synth.SetOutputToWaveFile($outPath, $fmt)
        $synth.Speak($fixture.Text)
        $synth.SetOutputToNull()
        Write-Host ("wrote {0} ({1} bytes): {2}" -f $fixture.File, (Get-Item $outPath).Length, $fixture.Text)
    } finally {
        $synth.Dispose()
    }
}
