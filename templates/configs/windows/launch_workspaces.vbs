Set WshShell = CreateObject("WScript.Shell")
Set fso = CreateObject("Scripting.FileSystemObject")
userProf = WshShell.ExpandEnvironmentStrings("%USERPROFILE%")
localAppData = WshShell.ExpandEnvironmentStrings("%LOCALAPPDATA%")
configDir = userProf & "\.config\komorebi"
ahkExe = userProf & "\scoop\apps\autohotkey\current\v2\AutoHotkey64.exe"
lockFile = configDir & "\launch_workspaces.lock"
hwndDump = localAppData & "\komorebi\komorebi.hwnd.json"
komoSock = localAppData & "\komorebi\komorebi.sock"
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

' 1. Self-heal ForegroundLockTimeout on every restart (Windows feature updates reset HKCU ForegroundLockTimeout to 200000ms,
' which causes komorebi.exe AllowSetForegroundWindow to fail during post-update login).
On Error Resume Next
fgTimeout = -1
fgTimeout = WshShell.RegRead("HKCU\Control Panel\Desktop\ForegroundLockTimeout")
If Err.Number <> 0 Or fgTimeout <> 0 Then
    Err.Clear
    WshShell.RegWrite "HKCU\Control Panel\Desktop\ForegroundLockTimeout", 0, "REG_DWORD"
    LogStartup "Self-healed HKCU ForegroundLockTimeout to 0 (was " & fgTimeout & ")"
End If
On Error GoTo 0

' 1b. Self-heal HKCU keyboard layout, hotkeys, and accessibility flags on logon.
keyboardGuard = "C:\Scripts\fix-keyboard-and-accessibility.ps1"
If fso.FileExists(keyboardGuard) Then
    WshShell.Run "C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe -NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File """ & keyboardGuard & """ -UserOnly -Quiet", 0, False
    LogStartup "Requested HKCU keyboard layout self-heal"
End If

' 2. Start AutoHotkey v2 keybinding daemon unconditionally first (also sets live Win32 SPI_SETFOREGROUNDLOCKTIMEOUT=0
' and keeps Win+Shift+O / Win+< shortcuts available even while Komorebi is still initializing).
ahkLaunched = False
If fso.FileExists(ahkExe) Then
    WshShell.Run """" & ahkExe & """ """ & configDir & "\komorebi.ahk""", 0, False
    ahkLaunched = True
End If

' 3. Start YASB status bar unconditionally (YASB's KomorebiEventListener automatically connects once Komorebi's named pipe is ready).
yasbExe = userProf & "\scoop\apps\yasb\current\yasb.exe"
If fso.FileExists(yasbExe) Then
    WshShell.Run "cmd /c tasklist /fi ""imagename eq yasb.exe"" | find /i ""yasb.exe"" >nul || start """" """ & yasbExe & """", 0, False
    LogStartup "YASB launch requested"
End If

' 4. Ensure Flow Launcher is running unconditionally.
flowExe = localAppData & "\FlowLauncher\Flow.Launcher.exe"
If fso.FileExists(flowExe) Then
    WshShell.Run "cmd /c tasklist /fi ""imagename eq Flow.Launcher.exe"" | find /i ""Flow.Launcher.exe"" >nul || start """" """ & flowExe & """", 0, False
End If

' 4b. Ensure nitshift per-app HDR/SDR daemon is running.
nitshiftExe = "C:\Scripts\nitshift.exe"
If fso.FileExists(nitshiftExe) Then
    WshShell.Run "cmd /c tasklist /fi ""imagename eq nitshift.exe"" | find /i ""nitshift.exe"" >nul || start """" """ & nitshiftExe & """ watch", 0, False
End If

' 5. Start Komorebi with a 20-attempt (~40s) readiness window to survive slow post-Windows-Update shell initialization.
komoReady = False
For startupAttempt = 1 To 20
    On Error Resume Next
    Set lockHandle = fso.CreateTextFile(lockFile, True)
    lockHandle.WriteLine(Now)
    lockHandle.Close
    On Error GoTo 0

    If WshShell.Run("""" & komoCli & """ query focused-workspace-index", 0, True) = 0 Then
        komoReady = True
        Exit For
    End If
    Set komoProcesses = GetObject("winmgmts:\\.\root\cimv2").ExecQuery("SELECT ProcessId FROM Win32_Process WHERE Name='komorebi.exe'")
    If komoProcesses.Count = 0 Then
        If fso.FileExists(komoSock) Then
            On Error Resume Next
            fso.DeleteFile komoSock, True
            If Err.Number = 0 Then
                LogStartup "Removed stale komorebi.sock before startup"
            End If
            Err.Clear
            On Error GoTo 0
        End If
        If ahkLaunched And startupAttempt <= 4 Then
            If startupAttempt = 1 Then
                LogStartup "Waiting for AHK foreground-handoff Komorebi bootstrap, attempt " & startupAttempt
            End If
        Else
            LogStartup "Starting Komorebi fallback via komorebic, attempt " & startupAttempt
            komoCommand = """" & komoCli & """ start --clean-state --config """ & configDir & "\komorebi.json"""
            WshShell.Run "cmd.exe /d /c """ & komoCommand & " >> """ & komoStartupLog & """ 2>&1""", 0, False
        End If
    End If
    WScript.Sleep 2000
Next
If Not komoReady Then
    komoReady = (WshShell.Run("""" & komoCli & """ query focused-workspace-index", 0, True) = 0)
End If
If Not komoReady Then
    LogStartup "FAILED: Komorebi control API not ready after bounded startup checks (YASB and AutoHotkey remain active)"
    If fso.FileExists(lockFile) Then fso.DeleteFile lockFile, True
    WScript.Quit 1
End If
LogStartup "Komorebi control API ready"

' 6. Quake Terminal is spawned on-demand via Alt+Space in AutoHotkey (komorebi.ahk)
' to prevent unwanted focus stealing / window popups on config reload.

' 7. Automatically restore all minimized windows and retile once Komorebi is ready
WScript.Sleep 600
WshShell.Run "powershell.exe -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File """ & configDir & "\restore_all.ps1""", 0, False
animCli = "C:\Scripts\vibe-komorebi-anim.exe"
If fso.FileExists(animCli) Then
    WshShell.Run """" & animCli & """ apply", 0, False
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
