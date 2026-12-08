' Launch Paseo daemon starter without creating a visible console.
Option Explicit
Dim shell, exitCode
Set shell = CreateObject("WScript.Shell")
shell.CurrentDirectory = "C:\Scripts"
exitCode = shell.Run("""C:\Users\nasroht\AppData\Local\Microsoft\WindowsApps\Microsoft.PowerShell_8wekyb3d8bbwe\pwsh.exe"" -NoProfile -NonInteractive -WindowStyle Hidden -File ""C:\Scripts\start-paseo-daemon.ps1""", 0, True)
WScript.Quit exitCode
