"""
title: 🎨 FLUX Studio & 🦄 Pony Diffusion
author: vibesetup
description: Prompt-synthesizing diffusion manifold pipeline with multiple artistic styles, RTX 5080 6K upscaling, and Pony Diffusion V6 XL
version: 1.1.0
licence: MIT
"""

import asyncio
import os
from pathlib import Path
from typing import Callable, Optional
import httpx
from pydantic import BaseModel, Field


class Pipe:
    class Valves(BaseModel):
        vibe_server_url: str = Field(
            default="http://127.0.0.1:8801/v1",
            description="Local Vibe-Server endpoint on Windows Speed Node",
        )
        llm_url: str = Field(
            default="http://100.96.121.73:4000/v1",
            description="LiteLLM endpoint on miniwin gateway",
        )
        llm_model: str = Field(
            default="vibe-fast",
            description="Text LLM used for visual prompt engineering",
        )
        llm_api_key: str = Field(
            default=(Path(os.path.expanduser("~/.config/vibesetup/litellm.key")).read_text().strip() if Path(os.path.expanduser("~/.config/vibesetup/litellm.key")).is_file() else os.environ.get("LITELLM_API_KEY", "")),
            description="LiteLLM API key",
        )
        timeout_seconds: int = Field(
            default=300,
            description="Timeout for diffusion and upscaling in seconds",
        )

    def __init__(self):
        self.type = "pipe"
        self.id = "flux_studio"
        self.valves = self.Valves()

    def pipes(self):
        return [
            {"id": "wallpaper_6k", "name": "🎨 FLUX 6K Wallpaper"},
            {"id": "wallpaper_1440p", "name": "🖥️ FLUX 1440p Wallpaper"},
            {"id": "kawaii_chibi", "name": "🧸 FLUX 3D Chibi Glossy (Kawaii)"},
            {"id": "retro_futurism", "name": "🌌 FLUX Retro Futurism"},
            {"id": "pop_surrealism", "name": "🍭 FLUX Pop Surrealism"},
            {"id": "photorealistic", "name": "📸 FLUX Photorealistic 35mm"},
            {"id": "quick_image", "name": "⚡ FLUX Quick Image (1:1)"},
            {"id": "pony_image", "name": "🦄 Pony Image"},
        ]

    def _get_style_config(self, model_id: str):
        mid = model_id.lower()
        if "pony" in mid:
            return {
                "name": "Pony Image",
                "is_wallpaper": False,
                "is_pony": True,
                "model": "Pony-Diffusion-V6-XL",
                "size": "1024x1024",
                "sys": (
                    "You are an expert anime and character prompt engineer for Pony Diffusion V6 XL (SDXL). "
                    "Convert the user's idea into Pony's signature format: "
                    "Start with 'score_9, score_8_up, score_7_up, score_6_up, score_5_up, score_4_up', "
                    "followed by an appropriate rating tag (e.g. 'rating:safe', 'rating:questionable', or 'rating:explicit' based on the user's prompt), "
                    "followed by comma-separated Danbooru/anime aesthetic tags describing the character, outfit, hair, eyes, setting, lighting, and composition. "
                    "Output ONLY the raw prompt string, with NO introductory text, NO quotes, NO conversational filler, and NO markdown code blocks."
                ),
                "negative_prompt": (
                    "score_6, score_5, score_4, score_3, score_2, score_1, source_pony, source_furry, "
                    "ugly, bad anatomy, bad hands, deformed, mutated, extra limbs, low quality, blurry, watermark"
                )
            }
        elif "6k" in mid:
            return {
                "name": "6K Widescreen Wallpaper",
                "is_wallpaper": True,
                "is_pony": False,
                "model": "FLUX.2-Klein-Wallpaper-6K",
                "size": "3840x2160",
                "sys": (
                    "You are an expert diffusion prompt engineer for FLUX.2. "
                    "Convert the user's idea into an ultra-detailed 6K widescreen wallpaper prompt. "
                    "Emphasize 16:9 panoramic composition, cinematic volumetric lighting, deep atmospheric perspective, "
                    "hyper-detailed surfaces, and 6k wallpaper resolution. "
                    "Output ONLY the raw prompt string, with NO introductory text, NO quotes, NO conversational filler, and NO markdown code blocks."
                )
            }
        elif "1440p" in mid:
            return {
                "name": "1440p QHD Wallpaper",
                "is_wallpaper": True,
                "is_pony": False,
                "model": "FLUX.2-Klein-Wallpaper-6K",
                "size": "2560x1440",
                "sys": (
                    "You are an expert diffusion prompt engineer for FLUX.2. "
                    "Convert the user's idea into a crisp 1440p desktop wallpaper prompt. "
                    "Emphasize 16:9 widescreen composition, sharp clarity, rich vibrant colors, high dynamic range lighting, "
                    "and 1440p wallpaper resolution. "
                    "Output ONLY the raw prompt string, with NO introductory text, NO quotes, NO conversational filler, and NO markdown code blocks."
                )
            }
        elif "kawaii" in mid or "chibi" in mid:
            return {
                "name": "3D Chibi Glossy (Kawaii)",
                "is_wallpaper": False,
                "is_pony": False,
                "model": "FLUX.2-Klein-4B",
                "size": "1024x1024",
                "sys": (
                    "You are an expert diffusion prompt engineer for FLUX.2. "
                    "Convert the user's idea into a 3D Chibi glossy figurine prompt in Kawaii aesthetic. "
                    "Emphasize cute proportions, smooth glossy vinyl and toy textures, soft studio rim lighting, "
                    "Octane 3D render look, charming facial expressions, and vibrant pastel accents. "
                    "Output ONLY the raw prompt string, with NO introductory text, NO quotes, NO conversational filler, and NO markdown code blocks."
                )
            }
        elif "retro" in mid:
            return {
                "name": "Retro Futurism",
                "is_wallpaper": True,
                "is_pony": False,
                "model": "FLUX.2-Klein-Wallpaper-6K",
                "size": "3840x2160",
                "sys": (
                    "You are an expert diffusion prompt engineer for FLUX.2. "
                    "Convert the user's idea into an iconic Retro-Futurism sci-fi prompt. "
                    "Emphasize 1980s aesthetic, Syd Mead and synthwave influences, analog film warmth, glowing neon against dark chrome, "
                    "vintage futuristic architecture and vehicles, 16:9 widescreen cinematic composition, and 6k wallpaper resolution. "
                    "Output ONLY the raw prompt string, with NO introductory text, NO quotes, NO conversational filler, and NO markdown code blocks."
                )
            }
        elif "surreal" in mid:
            return {
                "name": "Pop Surrealism",
                "is_wallpaper": False,
                "is_pony": False,
                "model": "FLUX.2-Klein-4B",
                "size": "1024x1024",
                "sys": (
                    "You are an expert diffusion prompt engineer for FLUX.2. "
                    "Convert the user's idea into a Pop Surrealism / Lowbrow art masterpiece prompt. "
                    "Emphasize dreamlike juxtapositions, saturated whimsical color palette, surreal symbolic elements, "
                    "intricate painterly textures, and evocative modern surrealist art style. "
                    "Output ONLY the raw prompt string, with NO introductory text, NO quotes, NO conversational filler, and NO markdown code blocks."
                )
            }
        elif "photo" in mid:
            return {
                "name": "Photorealistic 35mm",
                "is_wallpaper": True,
                "is_pony": False,
                "model": "FLUX.2-Klein-Wallpaper-6K",
                "size": "3840x2160",
                "sys": (
                    "You are an expert diffusion prompt engineer for FLUX.2. "
                    "Convert the user's idea into an authentic, raw 35mm photograph prompt. "
                    "Emphasize natural unedited lighting, subtle film grain, natural depth of field, real-world documentary aesthetic, "
                    "hyper-detailed skin and material textures, 16:9 panoramic framing, and 6k resolution. "
                    "Output ONLY the raw prompt string, with NO introductory text, NO quotes, NO conversational filler, and NO markdown code blocks."
                )
            }
        else:
            return {
                "name": "Quick Square Image",
                "is_wallpaper": False,
                "is_pony": False,
                "model": "FLUX.2-Klein-4B",
                "size": "1024x1024",
                "sys": (
                    "You are an expert diffusion prompt engineer for FLUX.2. "
                    "Convert the user's idea into a descriptive, high-quality visual prompt. "
                    "Focus on lighting, composition, and fine visual details. "
                    "Output ONLY the raw prompt string, with NO introductory text, NO quotes, NO conversational filler, and NO markdown code blocks."
                )
            }

    async def pipe(
        self,
        body: dict,
        __user__: Optional[dict] = None,
        __event_emitter__: Optional[Callable] = None,
        __task__: Optional[str] = None,
        __metadata__: Optional[dict] = None,
    ) -> str:
        messages = body.get("messages", [])
        if not messages:
            return "No prompt provided."

        user_input = messages[-1].get("content", "")

        # Intercept background UI tasks (title, tags, follow-up questions)
        # Never route non-image background tasks to diffusion!
        is_task = bool(__task__)
        if not is_task:
            lower_input = user_input.lower()
            if any(k in lower_input for k in [
                '"tags"',
                '"follow_ups"',
                "generate a concise title",
                "suggest 3 to 5 follow-up",
                "generate 1-3 broad tags",
                "title for the chat"
            ]):
                is_task = True

        if is_task:
            try:
                headers = {
                    "Authorization": f"Bearer {self.valves.llm_api_key}",
                    "Content-Type": "application/json",
                }
                async with httpx.AsyncClient(timeout=15.0) as client:
                    resp = await client.post(
                        f"{self.valves.llm_url}/chat/completions",
                        json={
                            "model": "vibe-fast",
                            "messages": messages,
                            "temperature": body.get("temperature", 0.7),
                            "max_tokens": body.get("max_tokens", 150),
                        },
                        headers=headers,
                    )
                    if resp.status_code == 200:
                        return resp.json()["choices"][0]["message"]["content"]
            except Exception:
                return ""

        # Remove any command prefixes like /6k, /pony if user typed them
        clean_input = user_input.lstrip("/").split(" ", 1)[-1] if user_input.startswith("/") else user_input

        model_id = body.get("model", "")
        cfg = self._get_style_config(model_id)

        # 1. Update status: Prompt expansion
        if __event_emitter__:
            status_text = (
                "🦄 Converting prompt to Pony V6 score tags with vibe-fast..."
                if cfg.get("is_pony")
                else f"🎨 Synthesizing {cfg['name']} prompt with vibe-fast on gateway..."
            )
            await __event_emitter__({
                "type": "status",
                "data": {
                    "description": status_text,
                    "done": False,
                },
            })

        # 2. Synthesize prompt using vibe-fast on gateway
        enhanced_prompt = clean_input
        try:
            headers = {
                "Authorization": f"Bearer {self.valves.llm_api_key}",
                "Content-Type": "application/json",
            }
            llm_payload = {
                "model": self.valves.llm_model,
                "messages": [
                    {"role": "system", "content": cfg["sys"]},
                    {"role": "user", "content": clean_input},
                ],
                "temperature": 0.7,
                "max_tokens": 300,
            }
            async with httpx.AsyncClient(timeout=30.0) as client:
                resp = await client.post(
                    f"{self.valves.llm_url}/chat/completions",
                    json=llm_payload,
                    headers=headers,
                )
                if resp.status_code == 200:
                    data = resp.json()
                    enhanced = data["choices"][0]["message"]["content"].strip()
                    # Strip any accidental wrapping
                    enhanced = enhanced.strip('"`').replace("```", "").strip()
                    if enhanced:
                        enhanced_prompt = enhanced
        except Exception as e:
            # Fall back to clean input if LLM call fails
            enhanced_prompt = clean_input

        # 3. Update status: Diffusion on RTX 5080
        if cfg.get("is_pony"):
            hardware_msg = "🦄 Generating on RTX 5080 (Pony Diffusion V6 XL)..."
        elif cfg["is_wallpaper"]:
            hardware_msg = "🚀 Generating 6K Wallpaper on RTX 5080 (FLUX.2 + Real-ESRGAN x4)..."
        else:
            hardware_msg = "⚡ Generating image on RTX 5080 (FLUX.2 Klein)..."

        if __event_emitter__:
            await __event_emitter__({
                "type": "status",
                "data": {
                    "description": hardware_msg,
                    "done": False,
                },
            })

        # 4. Invoke local vibe-server OpenAI endpoint
        gen_payload = {
            "model": cfg.get("model", "FLUX.2-Klein-4B"),
            "prompt": enhanced_prompt,
            "size": cfg["size"],
        }
        if cfg.get("is_pony") and "negative_prompt" in cfg:
            gen_payload["negative_prompt"] = cfg["negative_prompt"]

        try:
            async with httpx.AsyncClient(timeout=self.valves.timeout_seconds) as client:
                gen_resp = await client.post(
                    f"{self.valves.vibe_server_url}/images/generations",
                    json=gen_payload,
                )
                if gen_resp.status_code != 200:
                    if __event_emitter__:
                        await __event_emitter__({
                            "type": "status",
                            "data": {
                                "description": f"❌ Generation failed: HTTP {gen_resp.status_code}",
                                "done": True,
                            },
                        })
                    return f"**Image Generation Error:** HTTP {gen_resp.status_code}\n\n```\n{gen_resp.text}\n```"

                data = gen_resp.json()
                b64_json = data["data"][0]["b64_json"]

                # Save image to Open WebUI cache directory so chat database stays tiny (KB instead of 50MB)
                img_url = f"data:image/png;base64,{b64_json}"
                try:
                    import base64
                    import uuid
                    from pathlib import Path
                    cache_dir = Path("D:/AI-Models/open-webui-data/cache/image")
                    cache_dir.mkdir(parents=True, exist_ok=True)
                    img_filename = f"{uuid.uuid4().hex[:12]}.png"
                    (cache_dir / img_filename).write_bytes(base64.b64decode(b64_json))
                    img_url = f"/cache/image/{img_filename}"
                except Exception:
                    pass

                if __event_emitter__:
                    await __event_emitter__({
                        "type": "status",
                        "data": {
                            "description": "✨ Generation complete!",
                            "done": True,
                        },
                    })

                md = f"![{cfg['name']}]({img_url})\n\n"
                md += f"### 🎨 Synthesized Prompt ({cfg['name']})\n> {enhanced_prompt}"
                return md

        except Exception as e:
            if __event_emitter__:
                await __event_emitter__({
                    "type": "status",
                    "data": {
                        "description": f"❌ Generation error: {str(e)}",
                        "done": True,
                    },
                })
            return f"**Generation Error:** {str(e)}"
