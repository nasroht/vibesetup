@echo off
rem launch_workspaces.cmd: Hyprland-like environment launcher for Windows 11
rem Starts Komorebi tiling window manager, Komorebi Bar, WHKD, and Flow Launcher

taskkill /f /im komorebi.exe 2>nul
taskkill /f /im komorebi-bar.exe 2>nul
taskkill /f /im whkd.exe 2>nul

echo Starting komorebi...
start "" "C:\Program Files\komorebi\bin\komorebi.exe" --config "%USERPROFILE%\komorebi.json"

timeout /t 1 /nobreak >nul

echo Starting komorebi-bar...
start "" "C:\Program Files\komorebi\bin\komorebi-bar.exe" --config "%USERPROFILE%\komorebi.bar.json"

echo Starting whkd...
start "" "C:\Program Files\whkd\bin\whkd.exe"

tasklist /fi "imagename eq Flow.Launcher.exe" | find /i "Flow.Launcher.exe" >nul
if errorlevel 1 (
    echo Starting Flow Launcher...
    start "" "%LOCALAPPDATA%\FlowLauncher\Flow.Launcher.exe"
)

echo Workspaces environment launched successfully.
