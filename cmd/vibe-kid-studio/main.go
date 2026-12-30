package main

import (
	"context"
	"flag"
	"log"
	"net/http"
	"os"
	"os/signal"
	"strings"
	"syscall"
	"time"

	"vibesetup/internal/kidstudio"
)

func main() {
	listen := flag.String("listen", "127.0.0.1:8860", "local listen address")
	hubURL := flag.String("hub-url", "http://100.96.121.73:8850", "miniwin vibe-family-hub Tailscale URL")
	tokenFile := flag.String("token-file", `C:\ProgramData\VibeFamily\secrets\family-hub.token`, "path to family bearer token")
	pythonExe := flag.String("python", `D:\AI-Models\studio-env\Scripts\python.exe`, "Python venv for FLUX/Wan")
	fluxScript := flag.String("flux-script", `D:\AI-Models\scripts\kid_flux_runner.py`, "local FLUX runner script")
	wanScript := flag.String("wan-script", `D:\AI-Models\scripts\kid_wan_runner.py`, "local Wan 1.3B runner script")
	outputsDir := flag.String("outputs-dir", `D:\AI-Models\outputs`, "local creations folder")
	queueDir := flag.String("queue-dir", `D:\AI-Models\archive-queue`, "offline retry queue for miniwin archive")
	ollamaURL := flag.String("ollama-url", "http://127.0.0.1:11434", "local Ollama URL")
	flag.Parse()

	if err := os.MkdirAll(*outputsDir, 0o700); err != nil {
		log.Fatalf("mkdir outputs: %v", err)
	}
	if err := os.MkdirAll(*queueDir, 0o700); err != nil {
		log.Fatalf("mkdir queue: %v", err)
	}

	token := ""
	if tb, err := os.ReadFile(*tokenFile); err == nil {
		token = strings.TrimSpace(string(tb))
	} else {
		log.Printf("warning: token file %s unreadable (%v); miniwin sync/offload disabled until present", *tokenFile, err)
	}

	archive := &kidstudio.ArchiveQueue{
		HubURL:   *hubURL,
		Token:    token,
		QueueDir: *queueDir,
	}
	ctx, cancel := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer cancel()
	archive.StartRetryLoop(ctx, 30*time.Second)

	runner := &kidstudio.Runner{
		PythonExe:  *pythonExe,
		FluxScript: *fluxScript,
		WanScript:  *wanScript,
		OutputsDir: *outputsDir,
		OllamaURL:  *ollamaURL,
		HubURL:     *hubURL,
		Token:      token,
		Archive:    archive,
	}

	srv := &http.Server{
		Addr:              *listen,
		Handler:           (&kidstudio.Server{Runner: runner, Archive: archive}).Handler(),
		ReadHeaderTimeout: 15 * time.Second,
		WriteTimeout:      15 * time.Minute,
		IdleTimeout:       120 * time.Second,
	}

	go func() {
		<-ctx.Done()
		sc, c := context.WithTimeout(context.Background(), 5*time.Second)
		defer c()
		_ = srv.Shutdown(sc)
	}()

	log.Printf("vibe-kid-studio listening on http://%s (outputs=%s, hub=%s)", *listen, *outputsDir, *hubURL)
	if err := srv.ListenAndServe(); err != nil && err != http.ErrServerClosed {
		log.Fatalf("server error: %v", err)
	}
}
