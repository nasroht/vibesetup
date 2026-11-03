Set WshShell = CreateObject("WScript.Shell")
Set fso = CreateObject("Scripting.FileSystemObject")
userProf = WshShell.ExpandEnvironmentStrings("%USERPROFILE%")
localAppData = WshShell.ExpandEnvironmentStrings("%LOCALAPPDATA%")
configDir = userProf & "\.config\komorebi"

' 1. Gracefully stop komorebi so all cloaked/hidden windows are restored
WshShell.Run "komorebic stop", 0, True
WScript.Sleep 400

' 2. Clean up any remaining processes
WshShell.Run "taskkill /f /im komorebi.exe /im komorebi-bar.exe /im whkd.exe", 0, True
WScript.Sleep 300

' 3. Start komorebi with config
WshShell.Run """C:\Program Files\komorebi\bin\komorebi.exe"" --config """ & configDir & "\komorebi.json""", 0, False
WScript.Sleep 600

' 4. Start komorebi-bar and whkd
WshShell.Run """C:\Program Files\komorebi\bin\komorebi-bar.exe"" --config """ & configDir & "\komorebi.bar.json""", 0, False
WshShell.Run """C:\Program Files\whkd\bin\whkd.exe"" --config """ & configDir & "\whkdrc""", 0, False

' 5. Automatically restore all minimized windows and retile
WScript.Sleep 600
WshShell.Run "powershell.exe -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File """ & configDir & "\restore_all.ps1""", 0, False

' Ensure Flow Launcher is running
flowExe = localAppData & "\FlowLauncher\Flow.Launcher.exe"
If fso.FileExists(flowExe) Then
    WshShell.Run "cmd /c tasklist /fi ""imagename eq Flow.Launcher.exe"" | find /i ""Flow.Launcher.exe"" >nul || start """" """ & flowExe & """", 0, False
End If