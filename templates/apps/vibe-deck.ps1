# ==============================================================================
# vibe-deck.ps1 — One-Key "OLED Music Deck" for Komorebi (Alt + D)
# Builds a Top / Bottom vertical split on Workspace 6 (HiFi, index 5):
#   - Top (~65% height):    Spotify.exe (Spicetify Catppuccin Mocha + StreamBeats Lofi)
#   - Bottom (~35% height): cava.exe (WASAPI Loopback 60fps Catppuccin Mocha Spectrum)
# HARD INVARIANT: Never moves, touches, or queries chrome.exe / browser windows.
# ==============================================================================
param(
    [string]$PlaylistUri = "spotify:playlist:4kAqBBEZQsBIXMIJl6u8tO"
)

$ErrorActionPreference = "SilentlyContinue"
$komorebic = "C:\Program Files\komorebi\bin\komorebic.exe"
$spotifyExe = Join-Path $HOME "scoop\apps\spotify\current\Spotify.exe"
if (-not (Test-Path $spotifyExe)) {
    $spotifyExe = Join-Path $env:APPDATA "Spotify\Spotify.exe"
}
$cavaExe = Join-Path $HOME "scoop\shims\cava.exe"
if (-not (Test-Path $cavaExe)) {
    $cavaExe = "cava.exe"
}

# 1. Switch to Workspace 6 (HiFi, 0-indexed = 5) and enforce HorizontalStack (Top/Bottom)
& $komorebic workspace-layout 0 5 horizontal-stack | Out-Null
& $komorebic focus-workspace 5 | Out-Null

# 2. Clean up any stale cava process so we get a clean 2-pane Top/Bottom split
Stop-Process -Name "cava" -Force -ErrorAction SilentlyContinue
Start-Sleep -Milliseconds 150

# 3. Launch or focus official Spotify with StreamBeats Lofi playlist URI
if (Test-Path $spotifyExe) {
    Start-Process -FilePath $spotifyExe -ArgumentList "--uri=$PlaylistUri"
} else {
    Start-Process $PlaylistUri
}

# Wait up to 3s for Spotify main window to appear on Workspace 6
for ($i = 0; $i -lt 20; $i++) {
    $sp = Get-Process -Name "Spotify" -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 }
    if ($sp) { break }
    Start-Sleep -Milliseconds 150
}

# 4. Launch Bottom pane: cava in a dedicated Windows Terminal window
$cavaCfg = Join-Path $HOME ".config\cava\config"
Start-Process -FilePath "wt.exe" -ArgumentList "-w new --title `"Cyberdeck Cava`" --suppressApplicationTitle `"$cavaExe`" -p `"$cavaCfg`""

# Wait for Cyberdeck Cava window to register and settle
Start-Sleep -Milliseconds 900

# 5. Ensure Workspace 6 is focused, Cava is bottom stack and Spotify is top master at 65% / 35%
& $komorebic workspace-rule title "Cyberdeck Cava" 0 5 | Out-Null
& $komorebic enforce-workspace-rules | Out-Null
& $komorebic focus-workspace 5 | Out-Null
& $komorebic layout-ratios -r 0.65 0.35 | Out-Null
& $komorebic retile | Out-Null
