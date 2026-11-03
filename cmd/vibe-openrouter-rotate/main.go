package main

import (
	"context"
	"encoding/json"
	"flag"
	"fmt"
	"os"
	"os/signal"
	"syscall"
	"time"

	"vibesetup/internal/openrouter"
)

// In Java terms:
// - main() is the public static void main(String[] args) entrypoint.
// - flag package parses command line arguments.
// - goroutines (`go func()`) are lightweight virtual threads (like Project Loom).

func main() {
	checkFlag := flag.Bool("check", false, "Check active pool status and key expiration")
	rotateFlag := flag.Bool("rotate", false, "Force key rotation immediately")
	autoFlag := flag.Bool("auto", false, "Rotate only if active keys expire within threshold or are dead")
	daemonFlag := flag.Bool("daemon", false, "Run in background daemon mode with periodic interval checks")
	intervalFlag := flag.Duration("interval", 6*time.Hour, "Daemon check interval (e.g. 1h, 6h, 12h)")

	thresholdHours := flag.Float64("threshold-hours", 24.0, "Threshold hours before expiration to trigger rotation (default: 24)")
	ttlDays := flag.Int("ttl-days", 30, "Lifetime in days for newly provisioned keys (default: 30)")
	limitUSD := flag.Float64("limit", 0, "Optional credit spend limit in USD (0 for none)")

	stateFile := flag.String("state-file", "config/openrouter_keys.json", "Path to key pool state JSON file")
	envFile := flag.String("env-file", ".env", "Path to .env file to sync keys into")
	litellmConfig := flag.String("litellm-config", "config/gateway/litellm-config.yaml", "Path to LiteLLM YAML configuration")

	flag.Parse()

	mgmtKey := os.Getenv("OPENROUTER_MANAGEMENT_KEY")
	if mgmtKey == "" {
		mgmtKey = os.Getenv("OPENROUTER_API_KEY")
	}

	client := openrouter.NewClient(mgmtKey, "", nil)
	pool := openrouter.NewMultiKeyPool(*stateFile)
	if err := pool.Load(); err != nil {
		fmt.Fprintf(os.Stderr, "Warning loading pool state: %v\n", err)
	}

	var limitPtr *float64
	if *limitUSD > 0 {
		limitPtr = limitUSD
	}

	rotator := openrouter.NewRotator(client, pool, openrouter.RotatorConfig{
		ThresholdHours: *thresholdHours,
		TTLDays:        *ttlDays,
		Limit:          limitPtr,
		EnvPath:        *envFile,
		LiteLLMPath:    *litellmConfig,
		DisableOldKeys: true,
	})

	ctx := context.Background()

	// 1. Check mode
	if *checkFlag || (!*rotateFlag && !*autoFlag && !*daemonFlag) {
		needsRot, reports, err := rotator.CheckPoolHealth(ctx)
		if err != nil {
			fmt.Fprintf(os.Stderr, "Health check error: %v\n", err)
			os.Exit(1)
		}

		output := map[string]any{
			"timestamp":      time.Now().UTC().Format(time.RFC3339),
			"needs_rotation": needsRot,
			"active_keys":    reports,
			"draining_count": len(pool.GetDrainingKeys()),
		}

		enc := json.NewEncoder(os.Stdout)
		enc.SetIndent("", "  ")
		_ = enc.Encode(output)

		if !*rotateFlag && !*autoFlag && !*daemonFlag {
			return
		}
	}

	// 2. Single-shot run (Force rotate or Auto)
	if !*daemonFlag {
		result, err := rotator.Rotate(ctx, *rotateFlag)
		if err != nil {
			fmt.Fprintf(os.Stderr, "Rotation failed: %v\n", err)
			os.Exit(1)
		}

		fmt.Println(result.Message)
		if result.NewHash != "" {
			fmt.Printf("Assigned Role: %s\n", result.RoleAssigned)
			fmt.Printf("Expires: %s\n", result.ExpiresAt.Format(time.RFC3339))
			fmt.Printf("Updated .env: %s\n", *envFile)
		}
		return
	}

	// 3. Daemon Mode: Runs continuous ticker
	fmt.Printf("Starting OpenRouter Multi-Key Pool Watcher (Interval: %v, Threshold: %.1fh)\n", *intervalFlag, *thresholdHours)
	ticker := time.NewTicker(*intervalFlag)
	defer ticker.Stop()

	sigChan := make(chan os.Signal, 1)
	signal.Notify(sigChan, os.Interrupt, syscall.SIGTERM)

	// Perform immediate initial check on daemon launch
	if res, err := rotator.Rotate(ctx, false); err == nil && res.NewHash != "" {
		fmt.Printf("[%s] Initial check: %s\n", time.Now().Format("15:04:05"), res.Message)
	}

	for {
		select {
		case <-sigChan:
			fmt.Println("\nReceived termination signal. Shutting down key watcher gracefully...")
			return
		case <-ticker.C:
			res, err := rotator.Rotate(ctx, false)
			if err != nil {
				fmt.Fprintf(os.Stderr, "[%s] Watcher error: %v\n", time.Now().Format("15:04:05"), err)
			} else if res.NewHash != "" {
				fmt.Printf("[%s] %s\n", time.Now().Format("15:04:05"), res.Message)
			} else {
				fmt.Printf("[%s] Heartbeat: Keys healthy (no rotation needed)\n", time.Now().Format("15:04:05"))
			}
		}
	}
}
