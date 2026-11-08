package main

import (
	"context"
	"encoding/json"
	"flag"
	"fmt"
	"io"
	"os"
	"os/signal"
	"path/filepath"
	"runtime"
	"strings"
	"time"

	"vibesetup/internal/gatewayauth"
	"vibesetup/internal/research"
	"vibesetup/internal/routeevidence"
)

func main() {
	jsonOutput := flag.Bool("json", false, "Return answer and routing evidence as JSON")
	quality := flag.String("fallback-reason", "", "Retry a previous inadequate Sonar result through Tavily + Sol High")
	flag.Parse()
	query := strings.Join(flag.Args(), " ")
	if query == "" {
		data, err := io.ReadAll(io.LimitReader(os.Stdin, 1<<20))
		if err != nil {
			fail("could not read query")
		}
		query = string(data)
	}
	key := gatewayauth.Key()
	if key == "" {
		fail("set VIBE_GATEWAY_KEY or LITELLM_API_KEY from your secure store")
	}
	base := os.Getenv("VIBE_GATEWAY_URL")
	if base == "" {
		base = os.Getenv("LITELLM_GATEWAY_URL")
	}
	if base == "" {
		base = "http://100.96.121.73:4000/v1"
	}
	bridge := os.Getenv("VIBE_TAVILY_MCP_PATH")
	if bridge == "" {
		if runtime.GOOS == "windows" {
			bridge = `C:\Scripts\litellm-mcp.py`
		} else {
			home, _ := os.UserHomeDir()
			bridge = filepath.Join(home, ".local", "bin", "litellm-mcp.py")
		}
	}
	python := os.Getenv("VIBE_MCP_PYTHON")
	if python == "" {
		python = "python3"
		if runtime.GOOS == "windows" {
			python = "python"
		}
	}
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt)
	defer stop()
	ctx, cancel := context.WithTimeout(ctx, 540*time.Second)
	defer cancel()
	g := research.Gateway{BaseURL: base, Key: key, OpenRouterKey: routeevidence.ProviderKey()}
	w := research.Workflow{Chat: g.Chat, Search: func(ctx context.Context, q string) (string, error) {
		searchCtx, done := context.WithTimeout(ctx, 45*time.Second)
		defer done()
		return research.Tavily(searchCtx, python, bridge, q)
	}}
	r, err := w.Run(ctx, query, *quality)
	if err != nil {
		fail(err.Error())
	}
	if *jsonOutput {
		if json.NewEncoder(os.Stdout).Encode(r) != nil {
			fail("could not write result")
		}
		return
	}
	fmt.Println(r.Text)
	fmt.Println("\nSources (URL syntax checked; content verification required):")
	for _, u := range r.Sources {
		fmt.Println("-", u)
	}
	fmt.Fprintf(os.Stderr, "research: response_model=%s observed_at=%s\n", r.Model, r.ObservedAt)
	fmt.Fprintf(os.Stderr, "research: verification=%s backend=%s\n", r.Routing.Verification, r.Routing.Backend)
	if r.FallbackReason != "" {
		fmt.Fprintln(os.Stderr, "research: Tavily + Sol High fallback:", r.FallbackReason)
	}
}

func fail(message string) { fmt.Fprintln(os.Stderr, "research:", message); os.Exit(1) }
