Set WshShell = CreateObject("WScript.Shell")
Set fso = CreateObject("Scripting.FileSystemObject")
userProf = WshShell.ExpandEnvironmentStrings("%USERPROFILE%")
localAppData = WshShell.ExpandEnvironmentStrings("%LOCALAPPDATA%")
configDir = userProf & "\.config\komorebi"
ahkExe = userProf & "\scoop\apps\autohotkey\current\v2\AutoHotkey64.exe"

' 1. Gracefully stop komorebi so all cloaked/hidden windows are restored
WshShell.Run "komorebic stop", 0, True
WScript.Sleep 400

' 2. Clean up any remaining or stale processes
WshShell.Run "taskkill /f /im komorebi.exe /im komorebi-bar.exe /im whkd.exe /im AutoHotkey64.exe", 0, True
WScript.Sleep 300

' 3. Start komorebi with config
WshShell.Run """C:\Program Files\komorebi\bin\komorebi.exe"" --config """ & configDir & "\komorebi.json""", 0, False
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
