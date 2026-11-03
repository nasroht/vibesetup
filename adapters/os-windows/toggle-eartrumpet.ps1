# VibeSetup - EarTrumpet Flyout Toggle
# Invokes vibe-audio.exe if available, otherwise uses native Win32/COM fallback
$vibeAudioBin = "C:\Scripts\vibe-audio.exe"
if (Test-Path $vibeAudioBin) {
    & $vibeAudioBin toggle-flyout
} else {
    Add-Type -Path "C:\Scripts\VibeAudioTools.dll"
    [VibeAudio.EarTrumpetControl]::ToggleFlyout()
}
