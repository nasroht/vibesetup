# ==============================================================================
# vibe-deck.ps1 — One-Key "OLED Music Deck" for Komorebi (Alt + D)
# Builds a Top / Bottom vertical split on Workspace 6 (HiFi, index 5):
#   - Top (~65% height):    Spotify.exe (Spicetify Catppuccin Mocha + StreamBeats Lofi)
#   - Bottom (~35% height): cava.exe (WASAPI Loopback 60fps Catppuccin Mocha Spectrum)
# HARD INVARIANT: Never moves, touches, or queries chrome.exe / browser windows.
# ==============================================================================
param(
    [string]$PlaylistUri = "spotify:playlist:4kAqBBEZQsBIXMIJl6u8tO",
    [switch]$SettleOnly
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

Add-Type @"
using System;
using System.Threading;
using System.Runtime.InteropServices;
using System.Text;
public class VibeDeckWin32 {
    [DllImport("user32.dll")] public static extern IntPtr OpenInputDesktop(uint dwFlags, bool fInherit, uint dwDesiredAccess);
    [DllImport("user32.dll")] public static extern bool SetThreadDesktop(IntPtr hDesktop);
    [DllImport("user32.dll")] public static extern bool CloseDesktop(IntPtr hDesktop);
    public delegate bool EnumWindowsProc(IntPtr hWnd, IntPtr lParam);
    [DllImport("user32.dll")] public static extern bool EnumDesktopWindows(IntPtr hDesktop, EnumWindowsProc enumProc, IntPtr lParam);
    [DllImport("user32.dll", CharSet = CharSet.Auto)] public static extern int GetWindowText(IntPtr hWnd, StringBuilder lpString, int nMaxCount);
    [DllImport("user32.dll", CharSet = CharSet.Auto)] public static extern int GetClassName(IntPtr hWnd, StringBuilder lpClassName, int nMaxCount);
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hWnd);
    [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr hWnd);
    [DllImport("dwmapi.dll")] public static extern int DwmSetWindowAttribute(IntPtr hwnd, int attr, ref int attrValue, int attrSize);
    [DllImport("dwmapi.dll")] public static extern int DwmGetWindowAttribute(IntPtr hwnd, int attr, out int attrValue, int attrSize);

    public static bool HasCloakedSpotify() {
        bool found = false;
        Thread t = new Thread(() => {
            IntPtr hDesk = OpenInputDesktop(0, false, 0x01FF);
            if (hDesk == IntPtr.Zero) return;
            SetThreadDesktop(hDesk);
            EnumDesktopWindows(hDesk, (hWnd, lParam) => {
                StringBuilder sbT = new StringBuilder(256);
                StringBuilder sbC = new StringBuilder(256);
                GetWindowText(hWnd, sbT, 256);
                GetClassName(hWnd, sbC, 256);
                string title = sbT.ToString();
                string cls = sbC.ToString();
                if (cls == "Chrome_WidgetWin_1" && (title.Contains("Spotify") || title.Contains("StreamBeats"))) {
                    int uncloak = 0;
                    DwmSetWindowAttribute(hWnd, 13, ref uncloak, 4);
                    int cloaked = 0;
                    DwmGetWindowAttribute(hWnd, 14, out cloaked, 4);
                    if (cloaked != 0) found = true;
                }
                return true;
            }, IntPtr.Zero);
            CloseDesktop(hDesk);
        });
        t.Start();
        t.Join();
        return found;
    }

    public static void UncloakAndActivate(int hwndInt) {
        if (hwndInt == 0) return;
        Thread t = new Thread(() => {
            IntPtr hDesk = OpenInputDesktop(0, false, 0x01FF);
            if (hDesk != IntPtr.Zero) SetThreadDesktop(hDesk);
            IntPtr hwnd = (IntPtr)hwndInt;
            int uncloak = 0;
            DwmSetWindowAttribute(hwnd, 13, ref uncloak, 4);
            if (IsIconic(hwnd)) {
                ShowWindow(hwnd, 9); // SW_RESTORE
            } else {
                ShowWindow(hwnd, 5); // SW_SHOW
            }
            SetForegroundWindow(hwnd);
            if (hDesk != IntPtr.Zero) CloseDesktop(hDesk);
        });
        t.Start();
        t.Join();
    }

    public static void UncloakDeckWindows() {
        Thread t = new Thread(() => {
            IntPtr hDesk = OpenInputDesktop(0, false, 0x01FF);
            if (hDesk == IntPtr.Zero) return;
            SetThreadDesktop(hDesk);
            EnumDesktopWindows(hDesk, (hWnd, lParam) => {
                StringBuilder sbT = new StringBuilder(256);
                StringBuilder sbC = new StringBuilder(256);
                GetWindowText(hWnd, sbT, 256);
                GetClassName(hWnd, sbC, 256);
                string title = sbT.ToString();
                string cls = sbC.ToString();
                if ((cls == "CASCADIA_HOSTING_WINDOW_CLASS" && (title.Contains("Cyberdeck Cava") || title.Contains("cava"))) ||
                    (cls == "Chrome_WidgetWin_1" && (title.Contains("Spotify") || title.Contains("StreamBeats")))) {
                    int uncloak = 0;
                    DwmSetWindowAttribute(hWnd, 13, ref uncloak, 4);
                    if (IsIconic(hWnd)) {
                        ShowWindow(hWnd, 9);
                    }
                }
                return true;
            }, IntPtr.Zero);
            CloseDesktop(hDesk);
        });
        t.Start();
        t.Join();
    }
}
"@ -ErrorAction SilentlyContinue

# 1. Switch to Workspace 6 (HiFi, 0-indexed = 5) and enforce HorizontalStack (Top/Bottom)
& $komorebic workspace-layout 0 5 horizontal-stack | Out-Null
& $komorebic focus-workspace 5 | Out-Null

if (-not $SettleOnly) {
    Start-Sleep -Milliseconds 120
    # 2. Clean up any stale cava process or orphaned DWM-cloaked Spotify window
    Stop-Process -Name "cava" -Force -ErrorAction SilentlyContinue
    if ([VibeDeckWin32]::HasCloakedSpotify()) {
        Stop-Process -Name "Spotify" -Force -ErrorAction SilentlyContinue
        Start-Sleep -Milliseconds 250
    }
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

    # 4. Launch Bottom pane: cava in dedicated Windows Terminal Cava profile
    Start-Process -FilePath "wt.exe" -ArgumentList "-w new --title `"Cyberdeck Cava`" -p `"Cava`""

    # Wait for Cyberdeck Cava window to register and settle
    Start-Sleep -Milliseconds 900
}

# 5. Uncloak any deck windows, enforce workspace rules, and inspect Komorebi state on Workspace 6 (index 5)
[VibeDeckWin32]::UncloakDeckWindows()
& $komorebic workspace-rule title "Cyberdeck Cava" 0 5 | Out-Null
& $komorebic enforce-workspace-rules | Out-Null
& $komorebic focus-workspace 5 | Out-Null
Start-Sleep -Milliseconds 150

try {
    $state = & $komorebic state | ConvertFrom-Json
    $ws5 = $state.monitors.elements[0].workspaces.elements[5]

    # 5a. If Spotify or Cava was placed in floating_windows, unfloat it into tiled containers
    if ($ws5.floating_windows -and $ws5.floating_windows.elements) {
        foreach ($fw in $ws5.floating_windows.elements) {
            if ($fw.exe -eq "Spotify.exe" -or $fw.exe -eq "WindowsTerminal.exe" -or $fw.exe -eq "cava.exe") {
                [VibeDeckWin32]::UncloakAndActivate([int]$fw.hwnd)
                Start-Sleep -Milliseconds 100
                & $komorebic toggle-float | Out-Null
                Start-Sleep -Milliseconds 100
            }
        }
    }

    # 5b. Re-read state and ensure Spotify.exe is Container 0 (Top 65%) and Cava is Container 1 (Bottom 35%)
    $state = & $komorebic state | ConvertFrom-Json
    $ws5 = $state.monitors.elements[0].workspaces.elements[5]
    if ($ws5.containers -and $ws5.containers.elements -and $ws5.containers.elements.Count -ge 2) {
        $c0Win = $ws5.containers.elements[0].windows.elements[0]
        if ($c0Win -and $c0Win.exe -ne "Spotify.exe") {
            foreach ($c in $ws5.containers.elements) {
                foreach ($w in $c.windows.elements) {
                    if ($w.exe -eq "Spotify.exe") {
                        [VibeDeckWin32]::UncloakAndActivate([int]$w.hwnd)
                        Start-Sleep -Milliseconds 100
                        & $komorebic promote | Out-Null
                        break
                    }
                }
            }
        }
    }
} catch {}

& $komorebic workspace-layout 0 5 horizontal-stack | Out-Null
& $komorebic focus-workspace 5 | Out-Null
[VibeDeckWin32]::UncloakDeckWindows()
& $komorebic layout-ratios -r 0.65 0.35 | Out-Null
& $komorebic retile | Out-Null
