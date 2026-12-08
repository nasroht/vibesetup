Option Explicit
Dim shell, pwshExe, scriptPath, cmd
Set shell = CreateObject("WScript.Shell")
shell.CurrentDirectory = "C:\Scripts"
pwshExe = "C:\Users\nasroht\AppData\Local\Microsoft\WindowsApps\Microsoft.PowerShell_8wekyb3d8bbwe\pwsh.exe"
If Not CreateObject("Scripting.FileSystemObject").FileExists(pwshExe) Then
    pwshExe = "pwsh.exe"
End If
scriptPath = "C:\Scripts\start-lmstudio-server.ps1"
cmd = """" & pwshExe & """ -ExecutionPolicy Bypass -NoProfile -NonInteractive -WindowStyle Hidden -File """ & scriptPath & """"
shell.Run cmd, 0, False
