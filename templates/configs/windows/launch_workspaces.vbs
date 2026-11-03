Set WshShell = CreateObject("WScript.Shell")
Set fso = CreateObject("Scripting.FileSystemObject")
userProf = WshShell.ExpandEnvironmentStrings("%USERPROFILE%")
localAppData = WshShell.ExpandEnvironmentStrings("%LOCALAPPDATA%")
configDir = userProf & "\.config\komorebi"

' Kill any existing instances first
WshShell.Run "taskkill /f /im komorebi.exe /im komorebi-bar.exe /im whkd.exe", 0, True

' Launch all 3 in the background silently using the relocated config path
WshShell.Run """C:\Program Files\komorebi\bin\komorebi.exe"" --config """ & configDir & "\komorebi.json""", 0, False
WScript.Sleep 500
WshShell.Run """C:\Program Files\komorebi\bin\komorebi-bar.exe"" --config """ & configDir & "\komorebi.bar.json""", 0, False
WshShell.Run """C:\Program Files\whkd\bin\whkd.exe"" --config """ & configDir & "\whkdrc""", 0, False

' Ensure Flow Launcher is running
flowExe = localAppData & "\FlowLauncher\Flow.Launcher.exe"
If fso.FileExists(flowExe) Then
    WshShell.Run "cmd /c tasklist /fi ""imagename eq Flow.Launcher.exe"" | find /i ""Flow.Launcher.exe"" >nul || start """" """ & flowExe & """", 0, False
End If