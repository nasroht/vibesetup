using System;
using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Text;
using System.Collections.Generic;

public class Summon {
    [DllImport("user32.dll")] public static extern bool ShowWindowAsync(IntPtr hWnd, int nCmdShow);
    [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr hWnd);
    [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr hWnd);
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hWnd);
    public delegate bool EnumWindowsProc(IntPtr hWnd, IntPtr lParam);
    [DllImport("user32.dll")] public static extern bool EnumWindows(EnumWindowsProc enumProc, IntPtr lParam);
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint processId);
    [DllImport("user32.dll", CharSet = CharSet.Auto)] public static extern int GetWindowText(IntPtr hWnd, StringBuilder lpString, int nMaxCount);
    [DllImport("user32.dll", CharSet = CharSet.Auto)] public static extern int GetClassName(IntPtr hWnd, StringBuilder lpClassName, int nMaxCount);

    public const int SW_RESTORE = 9;

    public static void Main(string[] args) {
        if (args.Length == 0) return;

        HashSet<string> targets = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        foreach (string t in args) {
            targets.Add(t);
        }

        EnumWindows((hWnd, lParam) => {
            uint pid;
            GetWindowThreadProcessId(hWnd, out pid);
            StringBuilder sbT = new StringBuilder(256);
            StringBuilder sbC = new StringBuilder(256);
            GetWindowText(hWnd, sbT, 256);
            GetClassName(hWnd, sbC, 256);
            string title = sbT.ToString();
            string cls = sbC.ToString();

            // Skip helper popup tooltips
            if (cls == "Qt5151QWindowPopupSaveBits") return true;

            string procName = "";
            try {
                procName = Process.GetProcessById((int)pid).ProcessName;
            } catch {}

            bool matches = false;
            foreach (string t in targets) {
                if (procName.IndexOf(t, StringComparison.OrdinalIgnoreCase) >= 0 ||
                    title.IndexOf(t, StringComparison.OrdinalIgnoreCase) >= 0) {
                    matches = true;
                    break;
                }
            }

            if (matches) {
                if (IsIconic(hWnd)) {
                    ShowWindowAsync(hWnd, SW_RESTORE);
                }
                SetForegroundWindow(hWnd);
            }
            return true;
        }, IntPtr.Zero);
    }
}
