$log = "C:\Scripts\tailscale-reset.log"
"=== Resetting Tailscale Server Mode ===" | Set-Content $log
try {
    & "C:\Program Files\Tailscale\tailscale.exe" set --unattended=false *>> $log
    & "C:\Program Files\Tailscale\tailscale.exe" up --reset --hostname miniwin --ssh *>> $log
    Stop-Process -Name tailscale-ipn -Force -ErrorAction SilentlyContinue
    Start-Process "C:\Program Files\Tailscale\tailscale-ipn.exe"
    "Tailscale reset completed successfully." | Add-Content $log
} catch {
    $_ | Add-Content $log
}
