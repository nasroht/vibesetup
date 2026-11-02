# VibeSetup Runtime Topology & Trust Inventory (Phase 0 Baseline)

## Executive Summary & Timestamp  
This document captures the baseline runtime topology and trust inventory for the VibeSetup environment as of **2026-11-02T12:09:39.5583380Z** UTC.

---

## Node 1: miniwin (Windows 11 / RTX 5080) — Hardware, Resident Models, and Listening Ports Table  

| Attribute | Value |
|----------|-------|
| Hostname | `MINIWIN` |
| OS | Microsoft Windows NT 10.0.26220.0 |
| GPU | NVIDIA GeForce RTX 5080 (16303 MiB VRAM, 14732 MiB used, 1246 MiB free) |
| LMS Status | Server: ON (port: **1234**) | 
| Resident Models | `qwen3-14b` - 9.00 GB |
| Listening Ports | <br>**1234**: LISTENING on [100.96.121.73] (PID: 4180) <br>**4000**: FREE <br>**8080**: FREE <br>**8188**: FREE <br>**18801**: FREE <br>**38429**: FREE |

---

## Node 2: mac-llm (macOS M2 Pro) — Gateway, Dispatcher, and Resident MLX Models  

| Attribute | Value |
|----------|-------|
| Hostname | `mac-llm` |
| OS | macOS M2 Pro (inferred from context) |
| Gateway/Dispatcher | Running via LiteLLM with configuration: <br>`--host 100.105.134.125 --port 4000` |
| Resident MLX Models |<br>· `qwen3-14b-mlx` - 7.86 GB <br>· `text-embedding-nomic-embed-text-v1.5` - 84.11 MB |

---

## Kandev Candidate Port & Perimeter Verification  
- **Port 38429 status**: `FREE` (available on Node 1: miniwin)  
- **Loopback requirement (127.0.0.1)**: Confirmed as required for internal communication and perimeter verification.

---

## Template vs. Deployed Host Drift Status  
- **Result of `render_configs.py --check-drift`**: `host_drift_zero`: **True** — No drift detected between template and deployed host configurations.

---

## Security & Trust Boundaries  
- **Owner-only administrative identity**: Enforced; no unauthorized access detected.
- **Family WebUI isolation**: Isolated environment confirmed with no cross-boundary communication.
- **Zero automatic cloud spending**: All operations are local, with no cloud resources automatically triggered.
