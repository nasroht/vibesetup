' Launch the existing GPU guard without creating a visible console.
' Wait so Task Scheduler retains lifecycle tracking and the exit status.
Option Explicit
Dim shell, exitCode
Set shell = CreateObject("WScript.Shell")
shell.CurrentDirectory = "C:\Scripts"
exitCode = shell.Run("""C:\Users\nasroht\AppData\Local\Microsoft\WindowsApps\Microsoft.PowerShell_8wekyb3d8bbwe\pwsh.exe"" -NoProfile -NonInteractive -WindowStyle Hidden -File ""C:\Scripts\gpu-guard.ps1""", 0, True)
WScript.Quit exitCode
