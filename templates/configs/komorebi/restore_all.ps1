# restore_all.ps1: Restores all minimized windows managed by Komorebi and retiles
Add-Type @"
using System;
using System.Runtime.InteropServices;
public class WinRestorer {
    [DllImport("user32.dll")]
    public static extern bool ShowWindowAsync(IntPtr hWnd, int nCmdShow);
    [DllImport("user32.dll")]
    public static extern bool IsIconic(IntPtr hWnd);
}
"@

try {
    $stateJson = komorebic state 2>$null
    if ($stateJson) {
        $state = $stateJson | ConvertFrom-Json
        foreach ($m in $state.monitors.elements) {
            foreach ($ws in $m.workspaces.elements) {
                foreach ($c in $ws.containers.elements) {
                    foreach ($w in $c.windows.elements) {
                        $h = [IntPtr]$w.hwnd
                        if ([WinRestorer]::IsIconic($h)) {
                            [WinRestorer]::ShowWindowAsync($h, 9) | Out-Null # 9 = SW_RESTORE
                        }
                    }
                }
                foreach ($w in $ws.floating_windows.elements) {
                    $h = [IntPtr]$w.hwnd
                    if ([WinRestorer]::IsIconic($h)) {
                        [WinRestorer]::ShowWindowAsync($h, 9) | Out-Null
                    }
                }
            }
        }
    }
} catch {}
komorebic retile 2>$null
