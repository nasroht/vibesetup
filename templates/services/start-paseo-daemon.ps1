$ErrorActionPreference = 'SilentlyContinue'
$env:PATH = "C:\Users\nasroht\scoop\shims;C:\Users\nasroht\scoop\apps\nodejs-lts\current;C:\Users\nasroht\scoop\apps\nodejs-lts\current\bin;C:\Users\nasroht\AppData\Roaming\npm;$env:PATH"
$pwFile = Join-Path $env:USERPROFILE ".paseo\.daemon-password"
if (Test-Path $pwFile) {
    $env:PASEO_PASSWORD = (Get-Content $pwFile -Raw).Trim()
}
$env:PASEO_HOST = "100.96.121.73:6767"
$active = Get-NetTCPConnection -LocalPort 6767 -State Listen -ErrorAction SilentlyContinue
if (-not $active) {
    $nodeExe = "C:\Users\nasroht\scoop\apps\nodejs-lts\current\node.exe"
    $paseoEntry = "C:\Users\nasroht\scoop\persist\nodejs-lts\bin\node_modules\@getpaseo\cli\bin\paseo"
    if ((Test-Path $nodeExe) -and (Test-Path $paseoEntry)) {
        & $nodeExe --disable-warning=DEP0040 $paseoEntry daemon start --timeout 30 | Out-Null
    } else {
        & "C:\Users\nasroht\scoop\shims\paseo.cmd" daemon start --timeout 30 | Out-Null
    }
}
