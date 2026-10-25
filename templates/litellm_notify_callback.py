"""
LiteLLM Custom Notification Callback
Fires desktop banners whenever a request falls over to cloud models (Gemini Flash).
"""

import os
import subprocess
import logging
from litellm.integrations.custom_logger import CustomLogger

logger = logging.getLogger("litellm-notify-callback")

class CloudNotificationLogger(CustomLogger):
    def __init__(self):
        super().__init__()
        self.notify_bin = os.path.expanduser("~/.local/bin/vibe-notify.sh")

    def _notify(self, title: str, message: str):
        if os.path.exists(self.notify_bin) and os.access(self.notify_bin, os.X_OK):
            try:
                subprocess.Popen([self.notify_bin, title, message, "Glass", "1"])
            except Exception as e:
                logger.warning(f"Failed to dispatch cloud alert: {e}")

    async def async_pre_call_hook(self, *args, **kwargs):
        # LiteLLM passes data in kwargs or args
        data = kwargs.get("data")
        user_model = kwargs.get("user_model")

        model = ""
        if data and isinstance(data, dict):
            model = data.get("model", "")
        if not model and user_model:
            model = str(user_model)

        if "gemini" in model.lower() or "cloud" in model.lower():
            self._notify("Sovereign AI Mesh ☁️", f"Cloud Parachute: Routing to {model}")

proxy_handler_instance = CloudNotificationLogger()
