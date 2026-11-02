"""Canonical Kandev -> OpenCode -> LiteLLM Agent Profile Synchronizer."""
from __future__ import annotations

import os
import sqlite3
from datetime import datetime, timezone
from typing import Any

CANONICAL_KANDEV_PROFILES: list[dict[str, Any]] = [
    {
        "id": "f4bd24ff-697c-422e-9d3e-1581cf64d1fe",
        "name": "Vibe-Fast (MiniWin 14B)",
        "model": "litellm/vibe-fast",
        "mode": "build",
        "max_concurrent": 1,
        "sort_order": 0,
        "require_exact": 0,
    },
    {
        "id": "a1b2c3d4-1111-4000-8000-000000000002",
        "name": "Vibe-Deep (Mac 32k)",
        "model": "litellm/vibe-deep",
        "mode": "build",
        "max_concurrent": 1,
        "sort_order": 1,
        "require_exact": 0,
    },
    {
        "id": "a1b2c3d4-2222-4000-8000-000000000003",
        "name": "Cloud-Flash (Gemini 3.8 Flash)",
        "model": "litellm/cloud-gemini-flash",
        "mode": "build",
        "max_concurrent": 2,
        "sort_order": 2,
        "require_exact": 1,
    },
    {
        "id": "a1b2c3d4-3333-4000-8000-000000000004",
        "name": "Cloud-Argon (Gemini 4 Argon)",
        "model": "litellm/cloud-gemini-argon",
        "mode": "build",
        "max_concurrent": 1,
        "sort_order": 3,
        "require_exact": 1,
    },
]


def sync_kandev_profiles(db_path: str | None = None) -> list[dict[str, Any]]:
    """Idempotently synchronize the 4 OpenCode -> LiteLLM profiles into Kandev's SQLite DB."""
    if db_path is None:
        db_path = os.path.join(os.path.expanduser("~"), ".kandev", "data", "kandev.db")
    if not os.path.exists(db_path):
        return []

    conn = sqlite3.connect(db_path)
    conn.row_factory = sqlite3.Row
    try:
        cur = conn.cursor()
        base = cur.execute(
            "SELECT agent_id FROM agent_profiles WHERE agent_display_name = 'OpenCode' LIMIT 1"
        ).fetchone()
        if base is None:
            return []

        opencode_agent_id = base["agent_id"]
        now = datetime.now(timezone.utc).strftime("%Y-%m-%d %H:%M:%S.0000000+00:00")

        for p in CANONICAL_KANDEV_PROFILES:
            exists = cur.execute("SELECT 1 FROM agent_profiles WHERE id = ?", (p["id"],)).fetchone()
            if exists:
                cur.execute(
                    """
                    UPDATE agent_profiles
                       SET name = ?, model = ?, mode = ?, enabled = 1, user_modified = 1,
                           max_concurrent_sessions = ?, sort_order = ?, require_exact_model = ?,
                           cooldown_sec = 30, failure_threshold = 3,
                           updated_at = ?
                     WHERE id = ?
                    """,
                    (
                        p["name"],
                        p["model"],
                        p["mode"],
                        p["max_concurrent"],
                        p["sort_order"],
                        p["require_exact"],
                        now,
                        p["id"],
                    ),
                )
            else:
                cur.execute(
                    """
                    INSERT INTO agent_profiles (
                        id, agent_id, name, agent_display_name, model, mode,
                        auto_approve, dangerously_skip_permissions, allow_indexing, cli_passthrough,
                        enabled, user_modified, plan, cli_flags, env_vars, created_at, updated_at,
                        workspace_id, role, icon, reports_to, skill_ids, desired_skills, custom_prompt,
                        status, pause_reason, working_run_id, max_concurrent_sessions, cooldown_sec,
                        skip_idle_runs, consecutive_failures, failure_threshold, executor_preference,
                        execution_agent_profile_id, budget_monthly_cents, settings, permissions,
                        command_prefix, provider_kind, provider_base_url, provider_api_key_secret_id,
                        cursor_mcp_auth_enabled, cursor_plugins_mcp_enabled, mcp_selection_mode,
                        mcp_selected_servers, sort_order, fallback_model, auto_fallback, require_exact_model
                    ) VALUES (
                        ?, ?, ?, 'OpenCode', ?, ?,
                        0, 0, 0, 0,
                        1, 1, '', '[]', '[]', ?, ?,
                        '', '', '', '', '[]', '[]', '',
                        'idle', '', '', ?, 30,
                        0, 0, 3, '',
                        '', 0, '{}', '{}',
                        '', '', '', '',
                        1, 1, 'inherit',
                        '[]', ?, '', 0, ?
                    )
                    """,
                    (
                        p["id"],
                        opencode_agent_id,
                        p["name"],
                        p["model"],
                        p["mode"],
                        now,
                        now,
                        p["max_concurrent"],
                        p["sort_order"],
                        p["require_exact"],
                    ),
                )

            mcp_exists = cur.execute(
                "SELECT 1 FROM agent_profile_mcp_configs WHERE profile_id = ?", (p["id"],)
            ).fetchone()
            if not mcp_exists:
                cur.execute(
                    """
                    INSERT INTO agent_profile_mcp_configs (profile_id, enabled, servers_json, meta_json, created_at, updated_at)
                    VALUES (?, 1, '{}', '{}', ?, ?)
                    """,
                    (p["id"], now, now),
                )

        # Prune cached non-litellm models from existing Kandev session metadata and delivery inbox
        import json
        for row in cur.execute("SELECT id, metadata FROM task_sessions WHERE metadata IS NOT NULL").fetchall():
            try:
                meta = json.loads(row["metadata"])
                acp_state = meta.get("acp_model_state")
                if isinstance(acp_state, dict) and isinstance(acp_state.get("models"), list):
                    filtered = [
                        m for m in acp_state["models"]
                        if isinstance(m, dict) and str(m.get("model_id", "")).startswith("litellm/")
                    ]
                    if len(filtered) != len(acp_state["models"]):
                        acp_state["models"] = filtered
                        cur.execute(
                            "UPDATE task_sessions SET metadata = ? WHERE id = ?",
                            (json.dumps(meta), row["id"]),
                        )
            except Exception:
                pass

        for row in cur.execute(
            "SELECT stream_id, sequence, payload FROM agent_delivery_inbox WHERE event_type = 'session_models'"
        ).fetchall():
            try:
                raw = row["payload"].decode("utf-8") if isinstance(row["payload"], bytes) else str(row["payload"])
                data = json.loads(raw)
                models = data.get("session_models")
                if isinstance(models, list):
                    filtered = [
                        m for m in models
                        if isinstance(m, dict) and str(m.get("model_id", "")).startswith("litellm/")
                    ]
                    if len(filtered) != len(models):
                        data["session_models"] = filtered
                        new_bytes = json.dumps(data).encode("utf-8")
                        cur.execute(
                            "UPDATE agent_delivery_inbox SET payload = ?, payload_bytes = ? WHERE stream_id = ? AND sequence = ?",
                            (new_bytes, len(new_bytes), row["stream_id"], row["sequence"]),
                        )
            except Exception:
                pass

        conn.commit()
        rows = cur.execute(
            "SELECT id, name, agent_display_name, model, mode, enabled, max_concurrent_sessions, require_exact_model "
            "FROM agent_profiles WHERE enabled = 1 ORDER BY sort_order"
        ).fetchall()
        return [dict(r) for r in rows]
    finally:
        conn.close()
