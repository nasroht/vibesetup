Set WshShell = CreateObject("WScript.Shell")
Set fso = CreateObject("Scripting.FileSystemObject")
userProf = WshShell.ExpandEnvironmentStrings("%USERPROFILE%")
localAppData = WshShell.ExpandEnvironmentStrings("%LOCALAPPDATA%")
configDir = userProf & "\.config\komorebi"
ahkExe = userProf & "\scoop\apps\autohotkey\current\v2\AutoHotkey64.exe"
lockFile = configDir & "\launch_workspaces.lock"
hwndDump = localAppData & "\komorebi\komorebi.hwnd.json"

' Prevent concurrent / re-entrant executions within 10 seconds
On Error Resume Next
If fso.FileExists(lockFile) Then
    Set lockInfo = fso.GetFile(lockFile)
    If DateDiff("s", lockInfo.DateLastModified, Now) < 10 Then
        WScript.Quit
    End If
End If
Set lockHandle = fso.CreateTextFile(lockFile, True)
lockHandle.WriteLine(Now)
lockHandle.Close
On Error GoTo 0

' 1. Gracefully stop komorebi so all cloaked/hidden windows are restored
On Error Resume Next
WshShell.Run "komorebic stop", 0, True
WScript.Sleep 400

' 2. Clean up any remaining or stale processes and stale hwnd dump
WshShell.Run "taskkill /f /im komorebi.exe /im komorebi-bar.exe /im whkd.exe /im AutoHotkey64.exe", 0, True
If fso.FileExists(hwndDump) Then fso.DeleteFile hwndDump, True
On Error GoTo 0
WScript.Sleep 300

' 3. Start komorebi with config and clean-state to avoid invalid HWND crashes
WshShell.Run """C:\Program Files\komorebi\bin\komorebi.exe"" --clean-state --config """ & configDir & "\komorebi.json""", 0, False
WScript.Sleep 600

' 4. Start AutoHotkey v2 keybinding daemon
If fso.FileExists(ahkExe) Then
    WshShell.Run """" & ahkExe & """ """ & configDir & "\komorebi.ahk""", 0, False
End If
WScript.Sleep 400

' 5. Pre-warm Quake Terminal in background with AlwaysOnTop
WshShell.Run "wt.exe -w _quake --title ""Quake Terminal"" --suppressApplicationTitle", 0, False

' 6. Automatically restore all minimized windows and retile
WScript.Sleep 600
WshShell.Run "powershell.exe -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File """ & configDir & "\restore_all.ps1""", 0, False

' 7. Ensure Flow Launcher is running
flowExe = localAppData & "\FlowLauncher\Flow.Launcher.exe"
If fso.FileExists(flowExe) Then
    WshShell.Run "cmd /c tasklist /fi ""imagename eq Flow.Launcher.exe"" | find /i ""Flow.Launcher.exe"" >nul || start """" """ & flowExe & """", 0, False
End If

' 8. Ensure TranslucentTB is running
tbExe = userProf & "\scoop\apps\translucenttb\current\TranslucentTB.exe"
If fso.FileExists(tbExe) Then
    WshShell.Run "cmd /c tasklist /fi ""imagename eq TranslucentTB.exe"" | find /i ""TranslucentTB.exe"" >nul || start """" """ & tbExe & """", 0, False
End If

' 9. Ensure YASB Top Status Bar is running
yasbExe = userProf & "\scoop\apps\yasb\current\yasb.exe"
If fso.FileExists(yasbExe) Then
    WshShell.Run "cmd /c tasklist /fi ""imagename eq yasb.exe"" | find /i ""yasb.exe"" >nul || start """" """ & yasbExe & """", 0, False
End If

' 10. Ensure Mica For Everyone is running
mfeExe = userProf & "\scoop\apps\micaforeveryone\current\MicaForEveryone.exe"
If fso.FileExists(mfeExe) Then
    WshShell.Run "cmd /c tasklist /fi ""imagename eq MicaForEveryone.exe"" | find /i ""MicaForEveryone.exe"" >nul || start """" """ & mfeExe & """", 0, False
End If

' Release lock
On Error Resume Next
If fso.FileExists(lockFile) Then fso.DeleteFile lockFile, True
On Error GoTo 0
