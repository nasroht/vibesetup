"""Cross-platform desktop notification dispatcher for VibeSetup."""

import argparse
import os
import platform
import subprocess
import sys


def notify_windows(title: str, message: str):
    """Deliver a native Windows Toast notification via WinRT or fallback to sound."""
    ps_cmd = f"""
    try {{
        [Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime] | Out-Null
        $template = [Windows.UI.Notifications.ToastTemplateType]::ToastText02
        $xml = [Windows.UI.Notifications.ToastNotificationManager]::GetTemplateContent($template)
        $textNodes = $xml.GetElementsByTagName("text")
        $textNodes[0].AppendChild($xml.CreateTextNode('{title}')) | Out-Null
        $textNodes[1].AppendChild($xml.CreateTextNode('{message}')) | Out-Null
        $toast = [Windows.UI.Notifications.ToastNotification]::new($xml)
        $notifier = [Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier("Sovereign.AI.Mesh")
        $notifier.Show($toast)
    }} catch {{
        [System.Media.SystemSounds]::Asterisk.Play()
    }}
    """
    try:
        subprocess.run(["powershell.exe", "-NoProfile", "-Command", ps_cmd], check=False, stderr=subprocess.DEVNULL)
    except Exception:
        pass


def notify_macos(title: str, message: str, sound: str = "Glass"):
    """Deliver a native macOS banner and chime via osascript."""
    apple_script = f'display notification "{message}" with title "{title}" sound name "{sound}"'
    try:
        subprocess.run(["osascript", "-e", apple_script], check=False, stderr=subprocess.DEVNULL)
    except Exception:
        pass


def forward_to_remote(title: str, message: str, target_host: str):
    """Forward notification across nodes via SSH."""
    if target_host in ("mac", "mac-llm"):
        cmd = ["ssh", "-o", "ConnectTimeout=2", "-o", "BatchMode=yes", "mac", f"~/.local/bin/vibe-notify.sh '{title}' '{message}' 'Glass' 0"]
    else:
        cmd = ["ssh", "-o", "ConnectTimeout=2", "-o", "BatchMode=yes", target_host, f"powershell.exe -NoProfile -ExecutionPolicy Bypass -File 'C:\\Scripts\\vibe-notify.ps1' -Title '{title}' -Message '{message}' -Sync 0"]

    try:
        subprocess.Popen(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    except Exception:
        pass


def main(argv=None):
    parser = argparse.ArgumentParser(description="Cross-platform notification dispatcher")
    parser.add_argument("title", nargs="?", default="Sovereign AI Mesh", help="Notification title")
    parser.add_argument("message", nargs="?", default="Notification", help="Notification body text")
    parser.add_argument("--sound", default="Glass", help="macOS alert sound (default: Glass)")
    parser.add_argument("--sync", type=int, default=1, choices=[0, 1], help="Forward to peer node (1 = yes, 0 = local only)")
    parser.add_argument("--target", default=None, help="Remote peer target host override")
    args = parser.parse_args(argv)

    current_os = platform.system()
    if current_os == "Windows":
        notify_windows(args.title, args.message)
        if args.sync == 1:
            remote_host = args.target or "mac"
            forward_to_remote(args.title, args.message, remote_host)
    elif current_os == "Darwin":
        notify_macos(args.title, args.message, sound=args.sound)
        if args.sync == 1:
            remote_host = args.target or "miniwin"
            forward_to_remote(args.title, args.message, remote_host)
    else:
        print(f"[{args.title}] {args.message}")

    return 0


if __name__ == "__main__":
    sys.exit(main())
