#!/usr/bin/env python3
"""Registers Open WebUI Action and Pipe functions, and ensures Mesh System Prompt."""

import json
import os
import sqlite3
import sys
import time

DB_PATH = r"D:\AI-Models\open-webui-data\webui.db"
TEMPLATES_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "templates"))


def register_actions():
    if not os.path.exists(DB_PATH):
        print(f"Error: Database not found at {DB_PATH}")
        sys.exit(1)

    conn = sqlite3.connect(DB_PATH)
    cursor = conn.cursor()

    admin_row = cursor.execute("SELECT id FROM user WHERE role = 'admin' LIMIT 1").fetchone()
    admin_id = admin_row[0] if admin_row else "admin"

    now = int(time.time())

    # 1. Run on Mac (SSH) - action, is_global=0 to prevent message clutter
    mac_file = os.path.join(TEMPLATES_DIR, "openwebui-action-run-mac.py")
    if os.path.exists(mac_file):
        with open(mac_file, "r", encoding="utf-8") as f:
            mac_code = f.read()

        mac_meta = json.dumps({
            "description": "Executes shell commands on MacBook Pro gateway (mac-llm) via SSH",
            "manifest": {}
        })

        cursor.execute("""
        INSERT INTO function (id, version_id, user_id, name, type, content, meta, valves, is_active, is_global, updated_at, created_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(id) DO UPDATE SET
            name = excluded.name,
            content = excluded.content,
            meta = excluded.meta,
            is_active = excluded.is_active,
            is_global = excluded.is_global,
            updated_at = excluded.updated_at
        """, ("run_on_mac", None, admin_id, "Run on Mac (SSH)", "action", mac_code, mac_meta, None, 1, 0, now, now))

    # 2. Run on Windows (PowerShell) - action, is_global=0 to prevent message clutter
    win_file = os.path.join(TEMPLATES_DIR, "openwebui-action-run-windows.py")
    if os.path.exists(win_file):
        with open(win_file, "r", encoding="utf-8") as f:
            win_code = f.read()

        win_meta = json.dumps({
            "description": "Executes PowerShell commands locally on Windows speed node (miniwin)",
            "manifest": {}
        })

        cursor.execute("""
        INSERT INTO function (id, version_id, user_id, name, type, content, meta, valves, is_active, is_global, updated_at, created_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(id) DO UPDATE SET
            name = excluded.name,
            content = excluded.content,
            meta = excluded.meta,
            is_active = excluded.is_active,
            is_global = excluded.is_global,
            updated_at = excluded.updated_at
        """, ("run_on_windows", None, admin_id, "Run on Windows (PowerShell)", "action", win_code, win_meta, None, 1, 0, now, now))

    # 3. FLUX Studio (Pipe manifold for styles & 6K wallpaper pipeline)
    pipe_file = os.path.join(TEMPLATES_DIR, "flux-studio-pipe.py")
    if os.path.exists(pipe_file):
        with open(pipe_file, "r", encoding="utf-8") as f:
            pipe_code = f.read()

        pipe_meta = json.dumps({
            "description": "Prompt-synthesizing diffusion manifold pipeline with multiple artistic styles and RTX 5080 6K upscaling",
            "manifest": {}
        })

        cursor.execute("""
        INSERT INTO function (id, version_id, user_id, name, type, content, meta, valves, is_active, is_global, updated_at, created_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(id) DO UPDATE SET
            name = excluded.name,
            content = excluded.content,
            meta = excluded.meta,
            is_active = excluded.is_active,
            is_global = excluded.is_global,
            updated_at = excluded.updated_at
        """, ("flux_studio", None, admin_id, "🎨 FLUX Studio", "pipe", pipe_code, pipe_meta, None, 1, 1, now, now))

    # Clean up legacy conversational image-studio custom model if present
    cursor.execute("DELETE FROM model WHERE id = 'image-studio'")

    conn.commit()
    print("Open WebUI functions updated successfully:")
    rows = cursor.execute("SELECT id, name, type, is_active, is_global FROM function").fetchall()
    for r in rows:
        print(f"  * {r[0]} -> {r[1]} (type={r[2]}, is_active={r[3]}, is_global={r[4]})")

    conn.close()


if __name__ == "__main__":
    register_actions()
