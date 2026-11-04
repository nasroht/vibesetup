package research

import (
	"bufio"
	"context"
	"encoding/json"
	"os"
	"strings"
	"testing"
	"time"
)

func TestTavilyMCPHandshakeAndBasicSearch(t *testing.T) {
	t.Setenv("VIBE_RESEARCH_MCP_FIXTURE", "1")
	exe, err := os.Executable()
	if err != nil {
		t.Fatal(err)
	}
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	text, err := Tavily(ctx, exe, "-test.run=TestMCPFixtureProcess", "fixture query")
	if err != nil || !strings.Contains(text, "https://example.org/official") {
		t.Fatalf("%q %v", text, err)
	}
}

func TestMCPFixtureProcess(t *testing.T) {
	if os.Getenv("VIBE_RESEARCH_MCP_FIXTURE") != "1" {
		return
	}
	scan := bufio.NewScanner(os.Stdin)
	enc := json.NewEncoder(os.Stdout)
	initialized := false
	for scan.Scan() {
		var request struct {
			ID     int             `json:"id"`
			Method string          `json:"method"`
			Params json.RawMessage `json:"params"`
		}
		if json.Unmarshal(scan.Bytes(), &request) != nil {
			os.Exit(2)
		}
		switch request.Method {
		case "initialize":
			enc.Encode(map[string]any{"jsonrpc": "2.0", "id": request.ID, "result": map[string]any{"protocolVersion": "2024-11-05", "capabilities": map[string]any{}}})
		case "notifications/initialized":
			initialized = true
		case "tools/call":
			var params struct {
				Name      string `json:"name"`
				Arguments struct {
					Query string `json:"query"`
					Depth string `json:"search_depth"`
					Max   int    `json:"max_results"`
				} `json:"arguments"`
			}
			json.Unmarshal(request.Params, &params)
			if !initialized || params.Name != "tavily_search" || params.Arguments.Query != "fixture query" || params.Arguments.Depth != "basic" || params.Arguments.Max != 5 {
				os.Exit(3)
			}
			enc.Encode(map[string]any{"jsonrpc": "2.0", "id": request.ID, "result": map[string]any{"content": []map[string]string{{"type": "text", "text": "https://example.org/official"}}}})
		default:
			os.Exit(4)
		}
	}
	os.Exit(0)
}
