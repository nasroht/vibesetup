Set WshShell = CreateObject("WScript.Shell")
Set fso = CreateObject("Scripting.FileSystemObject")
userProf = WshShell.ExpandEnvironmentStrings("%USERPROFILE%")
localAppData = WshShell.ExpandEnvironmentStrings("%LOCALAPPDATA%")
configDir = userProf & "\.config\komorebi"
ahkExe = userProf & "\scoop\apps\autohotkey\current\v2\AutoHotkey64.exe"
lockFile = configDir & "\launch_workspaces.lock"
hwndDump = localAppData & "\komorebi\komorebi.hwnd.json"
komoExe = "C:\Program Files\komorebi\bin\komorebi.exe"
komoCli = "C:\Program Files\komorebi\bin\komorebic.exe"
startupLog = userProf & "\.config\vibesetup\desktop-startup.log"
komoStartupLog = userProf & "\.config\vibesetup\komorebi-startup.log"

' Compile-only diagnostic: VBScript parses the whole file before this exits.
If WScript.Arguments.Named.Exists("validate") Then WScript.Quit 0

' Prevent re-entrant launches while the bounded readiness checks are running.
On Error Resume Next
If fso.FileExists(lockFile) Then
    Set lockInfo = fso.GetFile(lockFile)
    If DateDiff("s", lockInfo.DateLastModified, Now) < 30 Then
        WScript.Quit
    End If
End If
Set lockHandle = fso.CreateTextFile(lockFile, True)
lockHandle.WriteLine(Now)
lockHandle.Close
On Error GoTo 0

' Keep a healthy manager. Login initialization can outlast a fixed 600ms sleep.
' Do not kill unrelated AutoHotkey scripts or create duplicate managers.
LogStartup "Desktop startup entered"
komoReady = False
For startupAttempt = 1 To 8
    If WshShell.Run("""" & komoCli & """ query focused-workspace-index", 0, True) = 0 Then
        komoReady = True
        Exit For
    End If
    Set komoProcesses = GetObject("winmgmts:\\.\root\cimv2").ExecQuery("SELECT ProcessId FROM Win32_Process WHERE Name='komorebi.exe'")
    If komoProcesses.Count = 0 Then
        LogStartup "Starting Komorebi, attempt " & startupAttempt
        komoCommand = """" & komoExe & """ --clean-state --log-level error --config """ & configDir & "\komorebi.json"""
        WshShell.Run "cmd.exe /d /c """ & komoCommand & " >> """ & komoStartupLog & """ 2>&1""", 0, False
    End If
    WScript.Sleep 1500
Next
If Not komoReady Then
    komoReady = (WshShell.Run("""" & komoCli & """ query focused-workspace-index", 0, True) = 0)
End If
If Not komoReady Then
    LogStartup "FAILED: Komorebi control API not ready after bounded startup checks"
    If fso.FileExists(lockFile) Then fso.DeleteFile lockFile, True
    WScript.Quit 1
End If
LogStartup "Komorebi control API ready"

' Start the bar immediately after the manager, before optional app warm-up.
yasbExe = userProf & "\scoop\apps\yasb\current\yasb.exe"
If fso.FileExists(yasbExe) Then
    WshShell.Run "cmd /c tasklist /fi ""imagename eq yasb.exe"" | find /i ""yasb.exe"" >nul || start """" """ & yasbExe & """", 0, False
    LogStartup "YASB launch requested"
End If

' 4. Start AutoHotkey v2 keybinding daemon
If fso.FileExists(ahkExe) Then
    WshShell.Run """" & ahkExe & """ """ & configDir & "\komorebi.ahk""", 0, False
End If
WScript.Sleep 400

' 5. Quake Terminal is spawned on-demand via Alt+Space in AutoHotkey (komorebi.ahk)
' to prevent unwanted focus stealing / window popups on config reload.

' 6. Automatically restore all minimized windows and retile
WScript.Sleep 600
WshShell.Run "powershell.exe -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File """ & configDir & "\restore_all.ps1""", 0, False

' 7. Ensure Flow Launcher is running
flowExe = localAppData & "\FlowLauncher\Flow.Launcher.exe"
If fso.FileExists(flowExe) Then
    WshShell.Run "cmd /c tasklist /fi ""imagename eq Flow.Launcher.exe"" | find /i ""Flow.Launcher.exe"" >nul || start """" """ & flowExe & """", 0, False
End If

' TranslucentTB is retired pending Windows compatibility; its config remains in Git.



' Release lock
On Error Resume Next
If fso.FileExists(lockFile) Then fso.DeleteFile lockFile, True
On Error GoTo 0

Sub LogStartup(message)
    On Error Resume Next
    Set logStream = fso.OpenTextFile(startupLog, 8, True)
    logStream.WriteLine Now & " " & message
    logStream.Close
    On Error GoTo 0
End Sub
