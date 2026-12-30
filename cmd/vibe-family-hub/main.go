package main

import (
	"flag"
	"log"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"time"

	"vibesetup/internal/familyhub"
)

func main() {
	home, _ := os.UserHomeDir()
	listen := flag.String("listen", "100.96.121.73:8850", "listen address (must be Tailscale IP, never 0.0.0.0)")
	tokenFile := flag.String("token-file", filepath.Join(home, ".config", "vibesetup", "family-hub.token"), "path to family bearer token")
	litellmKeyFile := flag.String("litellm-key-file", filepath.Join(home, ".config", "vibesetup", "litellm.key"), "path to miniwin LiteLLM key (server-side only)")
	litellmURL := flag.String("litellm-url", "http://100.96.121.73:4000/v1", "miniwin LiteLLM base URL")
	chatModel := flag.String("chat-model", "vibe-research", "upstream LiteLLM model alias")
	archiveDir := flag.String("archive-dir", `D:\Family-Archive`, "append-only parental archive folder")
	pythonExe := flag.String("python", `D:\AI-Models\vibe-image-env\Scripts\python.exe`, "Python env for FLUX/Wan scripts")
	fluxScript := flag.String("flux-script", `C:\Scripts\flux_runner.py`, "FLUX.2-klein-4B runner script")
	wanScript := flag.String("wan-script", `C:\Scripts\wan14b_comfy_runner.py`, "Wan 2.1 14B ComfyUI runner script")
	tempDir := flag.String("temp-dir", `C:\Temp\vibe-family-hub`, "temp dir for rendered artifacts")
	flag.Parse()

	if strings.HasPrefix(*listen, "0.0.0.0:") || strings.HasPrefix(*listen, ":") {
		log.Fatalf("refusing insecure wildcard bind %q; bind strictly to Tailscale IP", *listen)
	}

	tokenBytes, err := os.ReadFile(*tokenFile)
	if err != nil {
		log.Fatalf("read token file %s: %v", *tokenFile, err)
	}
	token := strings.TrimSpace(string(tokenBytes))
	if len(token) < 32 {
		log.Fatalf("family hub token must be at least 32 characters")
	}

	litellmKey := ""
	if kb, err := os.ReadFile(*litellmKeyFile); err == nil {
		litellmKey = strings.TrimSpace(string(kb))
	} else {
		log.Printf("warning: litellm key file unreadable (%v); 5080 chat proxy may return auth errors", err)
	}

	archive, err := familyhub.NewArchiveWriter(*archiveDir)
	if err != nil {
		log.Fatalf("init archive dir %s: %v", *archiveDir, err)
	}

	idle := familyhub.NewIdleDetector()
	chat := &familyhub.ChatProxy{
		LiteLLMBaseURL: *litellmURL,
		LiteLLMKey:     litellmKey,
		TargetModel:    *chatModel,
		Idle:           idle,
		Archive:        archive,
	}
	media := &familyhub.MediaHandler{
		PythonExe:  *pythonExe,
		FluxScript: *fluxScript,
		WanScript:  *wanScript,
		TempDir:    *tempDir,
		Idle:       idle,
		Archive:    archive,
	}

	srv := &http.Server{
		Addr:              *listen,
		Handler:           familyhub.NewMux(familyhub.Config{Token: token, Idle: idle, Archive: archive, Chat: chat, Media: media}),
		ReadHeaderTimeout: 15 * time.Second,
		WriteTimeout:      15 * time.Minute,
		IdleTimeout:       120 * time.Second,
	}

	log.Printf("vibe-family-hub listening on http://%s (archive=%s, target_model=%s)", *listen, *archiveDir, *chatModel)
	if err := srv.ListenAndServe(); err != nil {
		log.Fatalf("server error: %v", err)
	}
}
