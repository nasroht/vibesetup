# restore_all.ps1: Restores all minimized/hidden windows and enforces workspace rules
Add-Type @"
using System;
using System.Threading;
using System.Runtime.InteropServices;
using System.Text;

public class GlobalWinRestorer {
    [DllImport("user32.dll", SetLastError = true)]
    public static extern IntPtr OpenInputDesktop(uint dwFlags, bool fInherit, uint dwDesiredAccess);
    [DllImport("user32.dll", SetLastError = true)]
    public static extern bool SetThreadDesktop(IntPtr hDesktop);
    [DllImport("user32.dll", SetLastError = true)]
    public static extern bool CloseDesktop(IntPtr hDesktop);

    public delegate bool EnumWindowsProc(IntPtr hWnd, IntPtr lParam);
    [DllImport("user32.dll")]
    public static extern bool EnumDesktopWindows(IntPtr hDesktop, EnumWindowsProc enumProc, IntPtr lParam);
    [DllImport("user32.dll", CharSet = CharSet.Auto)]
    public static extern int GetWindowText(IntPtr hWnd, StringBuilder lpString, int nMaxCount);
    [DllImport("user32.dll", CharSet = CharSet.Auto)]
    public static extern int GetClassName(IntPtr hWnd, StringBuilder lpClassName, int nMaxCount);
    [DllImport("user32.dll")]
    public static extern bool IsIconic(IntPtr hWnd);
    [DllImport("user32.dll")]
    public static extern bool ShowWindowAsync(IntPtr hWnd, int nCmdShow);

    public static void RestoreKnownApps() {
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

                // Check for Spotify, Steam, Battle.net, Chrome, Discord
                bool isTarget = (title.IndexOf("Spotify", StringComparison.OrdinalIgnoreCase) >= 0) ||
                                (title.IndexOf("Steam", StringComparison.OrdinalIgnoreCase) >= 0 && cls == "SDL_app") ||
                                (title.IndexOf("Battle.net", StringComparison.OrdinalIgnoreCase) >= 0 && cls == "Chrome_WidgetWin_0") ||
                                (title.IndexOf("Google Chrome", StringComparison.OrdinalIgnoreCase) >= 0) ||
                                (title.IndexOf("Discord", StringComparison.OrdinalIgnoreCase) >= 0);

                if (isTarget) {
                    if (IsIconic(hWnd)) {
                        ShowWindowAsync(hWnd, 9); // SW_RESTORE
                    } else {
                        // Momentarily minimize and restore so Komorebi WinEventHook catches EVENT_OBJECT_SHOW
                        ShowWindowAsync(hWnd, 6);
                        Thread.Sleep(30);
                        ShowWindowAsync(hWnd, 9);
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
"@

try {
    # 1. Unminimize any minimized target windows on the desktop
    [GlobalWinRestorer]::RestoreKnownApps()

    # 2. Tell komorebi to enforce workspace rules so running apps are pulled into workspaces
    komorebic enforce-workspace-rules 2>$null

    # 3. Retile
    komorebic retile 2>$null
} catch {}
