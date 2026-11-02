# Kandev Windows Preflight, CLI Matrix & Invariant Baseline (VS-003)

## Invariant Regression Baseline  
All **142 unit tests passed**, confirming zero regressions in the current build.

---

## Installed CLI & Runtime Discovery Matrix  

| CLI       | Installed | Source                                                                 |
|-----------|-----------|------------------------------------------------------------------------|
| git       | ✅ Yes    | `C:\Program Files\Git\cmd\git.exe`                                     |
| scoop     | ✅ Yes    | `C:\Users\nasroht\scoop\shims\scoop.ps1`                              |
| node      | ❌ No     | -                                                                      |
| npm       | ❌ No     | -                                                                      |
| python    | ✅ Yes    | `C:\Users\nasroht\scoop\shims\python.exe`                             |
| pwsh      | ✅ Yes    | `C:\Users\nasroht\AppData\Local\Microsoft\WindowsApps\pwsh.exe`       |
| opencode  | ✅ Yes    | `C:\Users\nasroht\scoop\shims\opencode.exe`                           |
| codex     | ✅ Yes    | `C:\Users\nasroht\AppData\Local\Programs\OpenAI\Codex\bin\codex.exe`  |
| aichat    | ✅ Yes    | `C:\Users\nasroht\scoop\shims\aichat.exe`                             |
| mods      | ✅ Yes    | `C:\Users\nasroht\scoop\shims\mods.exe`                               |
| kandev    | ❌ No     | -                                                                      |

---

## Kandev Package & Lockdown Specification  
- **Scoop bucket**: [https://github.com/kdlbs/scoop-kandev](https://github.com/kdlbs/scoop-kandev)  
- **Pre-launch config file**: `~/.kandev/config.yaml`  
  - Configuration:  
    ```yaml
    server:
      host: 127.0.0.1
      port: 38429
    ```

---

## Windows Supervision & Threat Model  
Kandev runs under a **normal owner account** on the loopback interface (`127.0.0.1`) to ensure isolation from external network threats and prevent unauthorized access. This configuration limits exposure by restricting communication to local processes only.

Windows SCM (Service Control Manager) service wrappers are **deferred until pilot acceptance** due to potential risks of unreviewed third-party services interacting with Kandev in a production environment, which could introduce instability or security vulnerabilities.

---

## Safe Rollback Procedure  
To safely rollback Kandev:  

1. Stop the Kandev process (if running).  
2. Remove the configuration directory:  
   ```bash
   rm -rf ~/.kandev
   ```
3. Uninstall via Scoop:  
   ```powershell
   scoop remove kandev
   ```
