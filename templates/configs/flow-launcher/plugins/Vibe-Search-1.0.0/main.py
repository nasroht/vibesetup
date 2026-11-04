import sys
import os
import subprocess
import urllib.request
import urllib.error
import json
from flowlauncher import FlowLauncher

GATEWAY_URL = os.environ.get("VIBE_GATEWAY_URL", "http://100.96.121.73:4000/v1")
GATEWAY_KEY = os.environ.get("VIBE_GATEWAY_KEY", "")
if not GATEWAY_KEY:
    try:
        with open(os.path.expanduser("~/.config/vibesetup/litellm.key")) as key_file:
            GATEWAY_KEY = key_file.read().strip()
    except OSError:
        pass

class VibeSearch(FlowLauncher):
    def query(self, query):
        query = query.strip()
        if not query:
            return [{
                "Title": "Vibe Search & Mesh Research",
                "SubTitle": "Type: vibe <search query> | End with ';;' for live AI answer",
                "IcoPath": "icon.png"
            }]

        results = []

        # If user ends with ;; -> Run live LiteLLM completion
        if query.endswith(";;"):
            prompt = query[:-2].strip()
            try:
                payload = json.dumps({
                    "model": "cloud-gemini-flash",
                    "messages": [
                        {"role": "system", "content": "You are a concise research assistant. Give a clear, direct answer in 1-3 sentences."},
                        {"role": "user", "content": prompt}
                    ],
                    "max_tokens": 400
                }).encode("utf-8")
                req = urllib.request.Request(
                    f"{GATEWAY_URL}/chat/completions",
                    data=payload,
                    headers={
                        "Authorization": f"Bearer {GATEWAY_KEY}",
                        "Content-Type": "application/json"
                    }
                )
                with urllib.request.urlopen(req, timeout=12) as resp:
                    data = json.loads(resp.read().decode("utf-8"))
                    answer = data["choices"][0]["message"]["content"].strip()
                    first_line = answer.split("\n")[0][:120]
                    results.append({
                        "Title": f"💡 {first_line}",
                        "SubTitle": "Enter: Copy response to clipboard",
                        "IcoPath": "icon.png",
                        "JsonRPCAction": {
                            "method": "copy_text",
                            "parameters": [answer]
                        }
                    })
            except Exception as e:
                results.append({
                    "Title": f"AI Error: {str(e)[:80]}",
                    "SubTitle": "Could not connect to LiteLLM gateway",
                    "IcoPath": "icon.png"
                })

        clean_q = query.rstrip(";").strip()

        # Option 1: Run vibe-search in Terminal
        results.append({
            "Title": f"🔍 Research with vibe-search: '{clean_q}'",
            "SubTitle": "Press Enter to launch research in Windows Terminal",
            "IcoPath": "icon.png",
            "JsonRPCAction": {
                "method": "run_terminal_search",
                "parameters": [clean_q]
            }
        })

        # Option 2: Run via mods in Terminal
        results.append({
            "Title": f"⚡ Ask mesh via mods: '{clean_q}'",
            "SubTitle": "Press Enter to run mods CLI with local AI model",
            "IcoPath": "icon.png",
            "JsonRPCAction": {
                "method": "run_terminal_mods",
                "parameters": [clean_q]
            }
        })

        # Option 3: Instant AI hint if not ending in ;;
        if not query.endswith(";;"):
            results.append({
                "Title": f"🤖 Inline AI: Add ';;' to get instant answer",
                "SubTitle": f"Type: vibe {clean_q};; to query LiteLLM directly in Flow Launcher",
                "IcoPath": "icon.png"
            })

        return results

    def run_terminal_search(self, query):
        cmd = f'wt.exe -w 0 nt pwsh -NoExit -Command "python -m vibesetup.tools.search \\"{query}\\""'
        subprocess.Popen(cmd, shell=True)

    def run_terminal_mods(self, query):
        cmd = f'wt.exe -w 0 nt pwsh -NoExit -Command "mods \\"{query}\\""'
        subprocess.Popen(cmd, shell=True)

    def copy_text(self, text):
        try:
            import pyperclip
            pyperclip.copy(text)
        except Exception:
            try:
                ps_cmd = f"Set-Clipboard -Value @'\n{text}\n'@"
                subprocess.run(["powershell.exe", "-NoProfile", "-Command", ps_cmd], check=False)
            except Exception:
                pass

if __name__ == "__main__":
    VibeSearch()
