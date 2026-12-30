<#
.SYNOPSIS
    Turns on Open WebUI authentication for an install that was created in no-auth mode.
.DESCRIPTION
    A no-auth Open WebUI has one passwordless default admin. This script stops Open WebUI,
    backs up webui.db, gives that admin an email and password, and writes auth-enabled.flag
    so run-open-webui.ps1 starts with WEBUI_AUTH=True, signup disabled and new users pending.
    Afterwards create one account per person (Admin Panel > Users).
.PARAMETER AdminEmail
    Email address for the admin login.
.PARAMETER DataDir
    Open WebUI data directory (default D:\AI-Models\open-webui-data).
.PARAMETER Python
    Python from the Open WebUI venv (needs bcrypt, which Open WebUI already depends on).
#>
param(
    [Parameter(Mandatory)][string]$AdminEmail,
    [string]$DataDir = 'D:\AI-Models\open-webui-data',
    [string]$Python  = 'D:\AI-Models\open-webui-env\Scripts\python.exe',
    [string]$PasswordEnvVar = ''
)
$ErrorActionPreference = 'Stop'
$db = Join-Path $DataDir 'webui.db'
if (-not (Test-Path $db)) { throw "No webui.db in $DataDir - nothing to migrate; a fresh install starts with auth ON." }

if ($PasswordEnvVar) {
    # Non-interactive path (used by tests): password comes from the named environment variable.
    $plain1 = [Environment]::GetEnvironmentVariable($PasswordEnvVar)
    $plain2 = $plain1
} else {
    $pw1 = Read-Host 'New admin password (min 12 chars)' -AsSecureString
    $pw2 = Read-Host 'Repeat password' -AsSecureString
    $plain1 = [Runtime.InteropServices.Marshal]::PtrToStringBSTR([Runtime.InteropServices.Marshal]::SecureStringToBSTR($pw1))
    $plain2 = [Runtime.InteropServices.Marshal]::PtrToStringBSTR([Runtime.InteropServices.Marshal]::SecureStringToBSTR($pw2))
}
if ($plain1 -ne $plain2 -or $plain1.Length -lt 12) { throw 'Passwords differ or are shorter than 12 characters.' }

if (Test-Path 'C:\Scripts\start-open-webui.ps1' -PathType Leaf) {
    if ($DataDir -eq 'D:\AI-Models\open-webui-data') { & 'C:\Scripts\start-open-webui.ps1' -Stop; Start-Sleep -Seconds 3 }
}

$backupDir = Join-Path $DataDir 'backups'
New-Item -ItemType Directory -Path $backupDir -Force | Out-Null
$backup = Join-Path $backupDir ('webui.db.pre-auth-{0}' -f (Get-Date -Format yyyyMMddHHmmss))
Copy-Item $db $backup -Force
Write-Host "Backup: $backup" -ForegroundColor Green

$script = @'
import os, sqlite3, sys, bcrypt
db, email, pw = sys.argv[1], sys.argv[2].strip().lower(), os.environ['OWUI_NEW_PASSWORD']
c = sqlite3.connect(db)
rows = c.execute("select id from user where role='admin'").fetchall()
if len(rows) != 1:
    sys.exit('Expected exactly one admin user, found %d; resolve manually.' % len(rows))
uid = rows[0][0]
h = bcrypt.hashpw(pw.encode(), bcrypt.gensalt()).decode()
c.execute('update auth set email=?, password=? where id=?', (email, h, uid))
c.execute('update user set email=? where id=?', (email, uid))
c.commit(); c.close(); print('admin credentials set for', email)
'@
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('owui-auth-{0}.py' -f [guid]::NewGuid().ToString('N'))
Set-Content -Path $tmp -Value $script -Encoding utf8
$env:OWUI_NEW_PASSWORD = $plain1
try { & $Python $tmp $db $AdminEmail } finally {
    Remove-Item Env:\OWUI_NEW_PASSWORD -ErrorAction SilentlyContinue
    Remove-Item $tmp -ErrorAction SilentlyContinue
}
if ($LASTEXITCODE -ne 0) { throw "Credential update failed; restore from $backup if needed." }

Set-Content -Path (Join-Path $DataDir 'auth-enabled.flag') -Value (Get-Date -Format o)
Write-Host 'Auth enabled. Start Open WebUI (C:\Scripts\start-open-webui.ps1), sign in, then add one account per person.' -ForegroundColor Green
