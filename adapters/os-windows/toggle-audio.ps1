# VibeSetup - Audio Output Device Toggle (Headphones <-> Speakers)
# Invokes vibe-audio.exe if available, otherwise uses native Win32/COM fallback
$vibeAudioBin = "C:\Scripts\vibe-audio.exe"
if (Test-Path $vibeAudioBin) {
    & $vibeAudioBin toggle-sink
} else {
    Add-Type -Path "C:\Scripts\VibeAudioTools.dll"
    $newDev = [VibeAudio.DeviceControl]::TogglePlaybackDevice()
    Write-Host "Switched audio playback to: $newDev"
}
