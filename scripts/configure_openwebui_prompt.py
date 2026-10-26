#!/usr/bin/env python3
"""Configures Open WebUI default system prompt for Sovereign Mesh command execution."""

import json
import os
import sqlite3
import sys

DB_PATH = r"D:\AI-Models\open-webui-data\webui.db"

MESH_SYSTEM_PROMPT = """You are the local systems and coding assistant for the Sovereign AI Mesh.

Cross-Node Environment:
- Mac Gateway (mac-llm / Apple Silicon M2 Pro): accessible via SSH host alias 'mac'.
- Windows Speed Node (miniwin / NVIDIA RTX 5080): local Windows host.

Execution Workflow:
When the user asks to check, inspect, or run commands on the Mac or Windows:
1. Provide the exact, executable command in a clean fenced code block:
   - Use ```bash ... ``` for Mac commands.
   - Use ```powershell ... ``` for Windows commands.
2. The user has "Run on Mac (SSH)" and "Run on Windows (PowerShell)" action buttons directly below your message in Open WebUI to execute your command with one click.
3. NEVER claim you cannot run commands, never apologize for being an AI, and never ask the user for SSH credentials, keys, or passwords. Simply output the command for the user to execute via the button."""


def update_prompt():
    if not os.path.exists(DB_PATH):
        print(f"Error: Database not found at {DB_PATH}")
        sys.exit(1)

    conn = sqlite3.connect(DB_PATH)
    cursor = conn.cursor()

    # 1. Update User Settings (applied to all new chats for the user)
    admin_row = cursor.execute("SELECT id, settings FROM user WHERE role = 'admin' LIMIT 1").fetchone()
    if admin_row:
        user_id, settings_json = admin_row
        settings = json.loads(settings_json) if settings_json else {}
        settings["system"] = MESH_SYSTEM_PROMPT
        cursor.execute("UPDATE user SET settings = ? WHERE id = ?", (json.dumps(settings), user_id))
        print(f"Updated default system prompt in user.settings for user {user_id}")

    # 2. Update default interface settings in config table if present
    cfg_row = cursor.execute("SELECT value FROM config WHERE key = 'ui.default_interface_settings'").fetchone()
    if cfg_row:
        cfg = json.loads(cfg_row[0]) if cfg_row[0] else {}
        cfg["system"] = MESH_SYSTEM_PROMPT
        cursor.execute("UPDATE config SET value = ? WHERE key = 'ui.default_interface_settings'", (json.dumps(cfg),))
        print("Updated default interface settings system prompt")

    conn.commit()
    conn.close()
    print("Configuration complete!")


if __name__ == "__main__":
    update_prompt()
