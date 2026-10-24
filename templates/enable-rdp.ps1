# Enable Remote Desktop in Registry
Set-ItemProperty -Path 'HKLM:\System\CurrentControlSet\Control\Terminal Server' -Name 'fDenyTSConnections' -Value 0 -Force

# Configure Network Level Authentication (NLA)
Set-ItemProperty -Path 'HKLM:\System\CurrentControlSet\Control\Terminal Server\WinStations\RDP-Tcp' -Name 'UserAuthentication' -Value 1 -Force

# Set TermService to Automatic and Start it
Set-Service -Name TermService -StartupType Automatic
Start-Service -Name TermService

# Enable Windows built-in RDP firewall rules
Get-NetFirewallRule | Where-Object { $_.Name -like "*RemoteDesktop*" } | Enable-NetFirewallRule

# Ensure Tailscale interface / port 3389 allows incoming RDP
New-NetFirewallRule -Name 'RDP-Tailscale-In-TCP' -DisplayName 'Remote Desktop (Tailscale Inbound TCP)' -Enabled True -Direction Inbound -Protocol TCP -LocalPort 3389 -Action Allow -ErrorAction SilentlyContinue | Out-Null
New-NetFirewallRule -Name 'RDP-Tailscale-In-UDP' -DisplayName 'Remote Desktop (Tailscale Inbound UDP)' -Enabled True -Direction Inbound -Protocol UDP -LocalPort 3389 -Action Allow -ErrorAction SilentlyContinue | Out-Null
