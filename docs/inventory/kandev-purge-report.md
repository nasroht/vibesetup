# Kandev Decommission & Artifact Purge Report (PAS-001)

## Process & Port Termination  
- **Kandev Processes:** Confirmed 0 processes remaining (`kandev_processes_remaining: 0`).  
- **TCP Port 38429:** Confirmed not listening (`port_38429_listening: false`).  

## Package & State Directory Removal  
- **Scoop Package/Bucket:** Successfully uninstalled (`scoop_kandev_uninstalled: true`).  
- **~/.kandev Directory:** Deleted successfully (`dot_kandev_deleted: true`).  

## Repository Artifact Cleanup  
The following Kandev-related artifacts were removed from the repository:

- `C:\Users\nasroht\Documents\Projects GH\vibesetup\docs\adr\0001-kandev-orchestration-pilot.md`  
- `C:\Users\nasroht\Documents\Projects GH\vibesetup\docs\inventory\kandev-localhost-receipt.json`  
- `C:\Users\nasroht\Documents\Projects GH\vibesetup\docs\inventory\kandev-localhost-report.md`  
- `C:\Users\nasroht\Documents\Projects GH\vibesetup\docs\inventory\kandev-preflight-evidence.json`  
- `C:\Users\nasroht\Documents\Projects GH\vibesetup\docs\inventory\kandev-preflight-matrix.md`  
- `C:\Users\nasroht\Documents\Projects GH\vibesetup\docs\inventory\vs005-vs006-pilot-acceptance.md`  
- `C:\Users\nasroht\Documents\Projects GH\vibesetup\docs\inventory\vs005-worktree-receipt.json`  
- `C:\Users\nasroht\Documents\Projects GH\vibesetup\docs\inventory\vs006-review-gate-receipt.json`  
- Legacy VS task scripts:  
  - `Invoke-VS001.ps1` to `Invoke-VS007.ps1`  
  - `Invoke-Wave1.ps1`, `Invoke-Wave2.ps1`  

All Kandev-related documentation, receipts, and legacy artifacts have been purged as per the decommission plan.
