# Kandev Localhost Installation & Perimeter Verification Report (VS-004)

## Installation & Binary Details
- **Binary Path:** `C:\Users\nasroht\scoop\shims\kandev.exe`
- **Version:** `v0.98.0`
- **Config Location:** `C:\Users\nasroht\.kandev\config.yaml`

## Loopback Perimeter Verification
- **Server Host:** `127.0.0.1` ✅
- **Port:** `38429` ✅
- **Wildcard Bind Detected:** `false` ✅

## Rollback Instructions
1. Stop the process using:  
   ```powershell
   taskkill /PID 42252 /F
   ```
2. Remove configuration file:  
   ```powershell
   del "C:\Users\nasroht\.kandev\config.yaml"
   ```
3. Uninstall Kandev via Scoop:  
   ```powershell
   scoop uninstall kandev
   ```
