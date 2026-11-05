Option Explicit
Dim shell, pwshExe, logPath, cmd, exitCode
Set shell = CreateObject("WScript.Shell")
shell.CurrentDirectory = "C:\Scripts"
pwshExe = "C:\Users\nasroht\AppData\Local\Microsoft\WindowsApps\Microsoft.PowerShell_8wekyb3d8bbwe\pwsh.exe"
logPath = shell.ExpandEnvironmentStrings("%USERPROFILE%\.config\litellm\gateway-miniwin.log")
cmd = """" & pwshExe & """ -ExecutionPolicy Bypass -NoProfile -NonInteractive -WindowStyle Hidden -Command ""& 'C:\Scripts\start-ai-gateway.ps1' *>> '" & logPath & "'"""
exitCode = shell.Run(cmd, 0, True)
WScript.Quit exitCode
