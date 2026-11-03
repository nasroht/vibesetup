"""
title: Run on Windows (PowerShell)
author: vibesetup
description: Executes PowerShell commands locally on Windows speed node (miniwin)
version: 0.1.0
licence: MIT
"""

import asyncio
import os
import re
import subprocess
from pydantic import BaseModel, Field
from typing import Any, Callable, Optional


class Action:
    class Valves(BaseModel):
        timeout: int = Field(default=45, description="Command timeout in seconds")
        max_output_chars: int = Field(default=4000, description="Maximum characters of output to display in chat")

    def __init__(self):
        self.valves = self.Valves()

    def _extract_command(self, content: str) -> str:
        blocks = re.findall(r"```([a-zA-Z0-9_-]*)\s*\n(.*?)```", content, re.DOTALL)
        if blocks:
            win_langs = {"powershell", "ps1", "pwsh", "cmd", "batch", "shell"}
            # Priority 1: explicitly tagged powershell/ps1/cmd/batch
            for lang, code in blocks:
                if lang.strip().lower() in win_langs and code.strip():
                    return code.strip()
            # Priority 2: first non-empty block
            for _, code in blocks:
                if code.strip():
                    return code.strip()

        # Fallback: short raw command (up to 3 lines) without markdown headings
        lines = [line.strip() for line in content.strip().splitlines() if line.strip()]
        if 0 < len(lines) <= 3 and not any(line.startswith(("#", ">", "- ", "* ")) for line in lines):
            return "\n".join(lines)

        return ""

    def _is_dangerous(self, cmd: str) -> tuple[bool, str]:
        dangerous_patterns = [
            (r"format\s+[a-z]:", "Drive format command"),
            (r"Remove-Item\s+.*-(?:Recurse|r)\s+.*[CDEF]:\\", "Root drive recursive deletion"),
            (r"\b(id_rsa|id_ed25519)\b", "Accessing private SSH keys"),
        ]
        for pattern, reason in dangerous_patterns:
            if re.search(pattern, cmd, re.IGNORECASE):
                return True, reason
        return False, ""

    async def action(
        self,
        body: dict,
        __user__=None,
        __event_emitter__: Optional[Callable[[dict], Any]] = None,
        __event_call__=None,
    ) -> Optional[dict]:
        content = ""
        if "messages" in body and isinstance(body["messages"], list) and len(body["messages"]) > 0:
            target_msg = None
            msg_id = body.get("id")
            if msg_id:
                for m in body["messages"]:
                    if m.get("id") == msg_id:
                        target_msg = m
                        break
            if not target_msg:
                target_msg = body["messages"][-1]
            content = target_msg.get("content", "")
        elif "content" in body and isinstance(body["content"], str):
            content = body["content"]

        if not content and body.get("chat_id") and body.get("id"):
            try:
                from open_webui.models.chats import Chats
                msg = await Chats.get_message_by_id_and_message_id(body["chat_id"], body["id"])
                if msg:
                    content = msg.get("content", "")
            except Exception:
                pass

        command = self._extract_command(content)
        if not command:
            if __event_emitter__:
                await __event_emitter__({
                    "type": "status",
                    "data": {"description": "No executable PowerShell command found in message.", "done": True}
                })
            return body

        is_bad, reason = self._is_dangerous(command)
        if is_bad:
            if __event_emitter__:
                await __event_emitter__({
                    "type": "status",
                    "data": {"description": f"Blocked: {reason}", "done": True}
                })
                await __event_emitter__({
                    "type": "message",
                    "data": {"content": f"\n\n> ⚠️ **Command Blocked**: Execution rejected by safety policy ({reason})."}
                })
            return body

        if __event_emitter__:
            await __event_emitter__({
                "type": "status",
                "data": {"description": "Executing command on Windows (PowerShell)...", "done": False}
            })

        def run_powershell():
            ps_args = [
                "powershell.exe",
                "-NoProfile",
                "-NonInteractive",
                "-ExecutionPolicy", "Bypass",
                "-Command",
                command,
            ]
            kwargs = {
                "capture_output": True,
                "text": True,
                "timeout": self.valves.timeout,
            }
            if sys.platform == "win32":
                kwargs["creationflags"] = getattr(subprocess, "CREATE_NO_WINDOW", 0x08000000)
            return subprocess.run(ps_args, **kwargs)

        try:
            res = await asyncio.to_thread(run_powershell)
            stdout = res.stdout.strip()
            stderr = res.stderr.strip()
            exit_code = res.returncode

            combined = []
            if stdout:
                combined.append(stdout)
            if stderr:
                combined.append(f"[stderr]\n{stderr}")
            output_text = "\n".join(combined) if combined else "(No output returned)"

            if len(output_text) > self.valves.max_output_chars:
                output_text = output_text[: self.valves.max_output_chars] + "\n... [truncated]"

            status_desc = f"Windows command completed (exit {exit_code})" if exit_code == 0 else f"Windows command failed (exit {exit_code})"
            if __event_emitter__:
                await __event_emitter__({
                    "type": "status",
                    "data": {"description": status_desc, "done": True}
                })
                formatted_message = (
                    f"\n\n---\n"
                    f"**▶ Executed on Windows (`miniwin` | Exit `{exit_code}`):**\n"
                    f"```powershell\n{command}\n```\n"
                    f"**Output:**\n"
                    f"```\n{output_text}\n```"
                )
                await __event_emitter__({
                    "type": "message",
                    "data": {"content": formatted_message}
                })

        except subprocess.TimeoutExpired:
            if __event_emitter__:
                await __event_emitter__({
                    "type": "status",
                    "data": {"description": f"PowerShell command timed out after {self.valves.timeout}s", "done": True}
                })
                await __event_emitter__({
                    "type": "message",
                    "data": {"content": f"\n\n> ⏱️ **Timed Out**: Execution exceeded {self.valves.timeout} seconds."}
                })
        except Exception as e:
            if __event_emitter__:
                await __event_emitter__({
                    "type": "status",
                    "data": {"description": f"Execution error: {str(e)}", "done": True}
                })
                await __event_emitter__({
                    "type": "message",
                    "data": {"content": f"\n\n> ❌ **PowerShell Execution Error**: {str(e)}"}
                })

        return body
