$code = @'
using System;
using System.Runtime.InteropServices;
using System.Text;
using System.Diagnostics;
using System.Collections.Generic;

namespace VibeAudio {
    [ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")]
    public class MMDeviceEnumeratorComObject { }

    [Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    public interface IMMDeviceEnumerator {
        int EnumAudioEndpoints(int dataFlow, int dwStateMask, out IMMDeviceCollection ppDevices);
        int GetDefaultAudioEndpoint(int dataFlow, int role, out IMMDevice ppEndpoint);
        int GetDevice(string pwstrId, out IMMDevice ppDevice);
        int RegisterEndpointNotificationCallback(IntPtr pClient);
        int UnregisterEndpointNotificationCallback(IntPtr pClient);
    }

    [Guid("0BD7A1BE-7A1A-44DB-8397-CC5392387B5E"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    public interface IMMDeviceCollection {
        int GetCount(out int pcDevices);
        int Item(int nDevice, out IMMDevice ppDevice);
    }

    [Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    public interface IMMDevice {
        int Activate(ref Guid iid, int dwClsCtx, IntPtr pActivationParams, [MarshalAs(UnmanagedType.IUnknown)] out object ppInterface);
        int OpenPropertyStore(int stgmAccess, out IPropertyStore ppProperties);
        int GetId([MarshalAs(UnmanagedType.LPWStr)] out string ppstrId);
        int GetState(out int pdwState);
    }

    [Guid("886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    public interface IPropertyStore {
        int GetCount(out int cProps);
        int GetAt(int iProp, out PropertyKey pkey);
        int GetValue(ref PropertyKey key, out PropVariant pv);
        int SetValue(ref PropertyKey key, ref PropVariant propvar);
        int Commit();
    }

    [StructLayout(LayoutKind.Sequential, Pack = 4)]
    public struct PropertyKey {
        public Guid fmtid;
        public int pid;
    }

    [StructLayout(LayoutKind.Explicit)]
    public struct PropVariant {
        [FieldOffset(0)] public short vt;
        [FieldOffset(8)] public IntPtr pszVal;
    }

    [ComImport, Guid("870af99c-171d-4f9e-af0d-e63df40c2bc9")]
    public class PolicyConfigClient { }

    [Guid("F8679F50-850A-41CF-9C72-430F290290C8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    public interface IPolicyConfig {
        int GetMixFormat(string pszDeviceName, IntPtr ppFormat);
        int GetDeviceFormat(string pszDeviceName, int bDefault, IntPtr ppFormat);
        int ResetDeviceFormat(string pszDeviceName);
        int SetDeviceFormat(string pszDeviceName, IntPtr pEndpointFormat, IntPtr pMixFormat);
        int GetProcessingPeriod(string pszDeviceName, int bDefault, IntPtr pmftDefaultPeriod, IntPtr pmftMinimumPeriod);
        int SetProcessingPeriod(string pszDeviceName, IntPtr pmftPeriod);
        int GetShareMode(string pszDeviceName, IntPtr pMode);
        int SetShareMode(string pszDeviceName, IntPtr pMode);
        int GetPropertyValue(string pszDeviceName, bool bFxStore, ref PropertyKey key, out PropVariant pv);
        int SetPropertyValue(string pszDeviceName, bool bFxStore, ref PropertyKey key, ref PropVariant pv);
        int SetDefaultEndpoint(string pszDeviceName, int role);
        int SetEndpointVisibility(string pszDeviceName, int bVisible);
    }

    public class Program {
        [DllImport("user32.dll", SetLastError = true)]
        public static extern IntPtr OpenDesktop(string lpszDesktop, int dwFlags, bool fInherit, uint dwDesiredAccess);
        [DllImport("user32.dll", SetLastError = true)]
        public static extern bool CloseDesktop(IntPtr hDesktop);
        public delegate bool EnumWindowsProc(IntPtr hWnd, IntPtr lParam);
        [DllImport("user32.dll")]
        public static extern bool EnumDesktopWindows(IntPtr hDesktop, EnumWindowsProc lpfn, IntPtr lParam);
        [DllImport("user32.dll")]
        public static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint lpdwProcessId);
        [DllImport("user32.dll")]
        public static extern int GetWindowText(IntPtr hWnd, StringBuilder text, int count);
        [DllImport("user32.dll")]
        public static extern int GetClassName(IntPtr hWnd, StringBuilder text, int count);
        [DllImport("user32.dll")]
        public static extern bool PostMessage(IntPtr hWnd, uint Msg, IntPtr wParam, IntPtr lParam);
        [DllImport("user32.dll")]
        public static extern bool IsWindowVisible(IntPtr hWnd);

        public static void Main(string[] args) {
            string cmd = args.Length > 0 ? args[0].ToLower() : "help";

            if (cmd == "toggle-flyout" || cmd == "eartrumpet") {
                ToggleEarTrumpet();
            } else if (cmd == "toggle-sink" || cmd == "switch-audio" || cmd == "toggle-audio") {
                ToggleAudio();
            } else {
                Console.WriteLine("Usage: vibe-audio.exe [toggle-flyout | toggle-sink]");
            }
        }

        private static void ToggleEarTrumpet() {
            var procs = Process.GetProcessesByName("EarTrumpet");
            if (procs.Length == 0) {
                Process.Start("explorer.exe", @"shell:AppsFolder\40459File-New-Project.EarTrumpet_725pr5jq8wr8a!EarTrumpet");
                return;
            }
            uint targetPid = (uint)procs[0].Id;

            IntPtr hDesk = OpenDesktop("Default", 0, false, 0x01FF);
            if (hDesk == IntPtr.Zero) return;

            bool isCurrentlyVisible = false;
            IntPtr flyoutHwnd = IntPtr.Zero;

            EnumDesktopWindows(hDesk, (hWnd, lParam) => {
                uint pid;
                GetWindowThreadProcessId(hWnd, out pid);
                if (pid == targetPid) {
                    var sbTitle = new StringBuilder(256);
                    GetWindowText(hWnd, sbTitle, 256);
                    if (sbTitle.ToString() == "EarTrumpet") {
                        flyoutHwnd = hWnd;
                        if (IsWindowVisible(hWnd)) isCurrentlyVisible = true;
                    }
                }
                return true;
            }, IntPtr.Zero);

            if (isCurrentlyVisible && flyoutHwnd != IntPtr.Zero) {
                PostMessage(flyoutHwnd, 0x0010, IntPtr.Zero, IntPtr.Zero);
            } else {
                EnumDesktopWindows(hDesk, (hWnd, lParam) => {
                    uint pid;
                    GetWindowThreadProcessId(hWnd, out pid);
                    if (pid == targetPid) {
                        var sbClass = new StringBuilder(256);
                        GetClassName(hWnd, sbClass, 256);
                        if (sbClass.ToString().Contains("WindowsForms10.Window")) {
                            PostMessage(hWnd, 0x0800, (IntPtr)135, (IntPtr)0x0202);
                        }
                    }
                    return true;
                }, IntPtr.Zero);
            }

            CloseDesktop(hDesk);
        }

        private static void ToggleAudio() {
            var enumerator = (IMMDeviceEnumerator)new MMDeviceEnumeratorComObject();
            IMMDeviceCollection coll;
            enumerator.EnumAudioEndpoints(0, 1, out coll);
            int count;
            coll.GetCount(out count);
            if (count < 2) {
                Console.WriteLine("Less than 2 playback devices found.");
                return;
            }

            IMMDevice defDev;
            enumerator.GetDefaultAudioEndpoint(0, 1, out defDev);
            string currentDefId = "";
            if (defDev != null) defDev.GetId(out currentDefId);

            var PKEY_Device_FriendlyName = new PropertyKey {
                fmtid = new Guid("A45C254E-DF1C-4EFD-8020-67D146A850E0"),
                pid = 14
            };

            var devices = new List<Tuple<string, string>>();
            int currentIndex = -1;

            for (int i = 0; i < count; i++) {
                IMMDevice dev;
                coll.Item(i, out dev);
                string id;
                dev.GetId(out id);
                IPropertyStore store;
                dev.OpenPropertyStore(0, out store);
                PropVariant pv;
                store.GetValue(ref PKEY_Device_FriendlyName, out pv);
                string name = Marshal.PtrToStringUni(pv.pszVal);
                devices.Add(Tuple.Create(id, name));
                if (id == currentDefId) currentIndex = i;
            }

            int nextIndex = (currentIndex + 1) % devices.Count;
            string nextId = devices[nextIndex].Item1;
            string nextName = devices[nextIndex].Item2;

            var policyConfig = (IPolicyConfig)new PolicyConfigClient();
            policyConfig.SetDefaultEndpoint(nextId, 0); // eConsole
            policyConfig.SetDefaultEndpoint(nextId, 1); // eMultimedia
            policyConfig.SetDefaultEndpoint(nextId, 2); // eCommunications

            Console.WriteLine("Switched audio playback to: " + nextName);
        }
    }
}
'@

$binDir = "C:\Scripts"
if (!(Test-Path $binDir)) { New-Item -ItemType Directory -Path $binDir -Force }
$binPath = Join-Path $binDir "vibe-audio.exe"

Add-Type -TypeDefinition $code -OutputAssembly $binPath -OutputType ConsoleApplication
Copy-Item -Path $binPath -Destination "adapters\os-windows\vibe-audio.exe" -Force
Write-Host "Successfully compiled vibe-audio.exe to: $binPath and adapters\os-windows\vibe-audio.exe"
