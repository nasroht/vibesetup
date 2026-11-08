// vibe-route-evidence enriches allowlisted metadata from the legacy MCP bridge.
// No prompt, completion, tool definitions, embedding or credential enters stdin.
package main

import (
	"context"
	"encoding/json"
	"fmt"
	"io"
	"os"
	"time"

	"vibesetup/internal/gatewayauth"
	"vibesetup/internal/routeevidence"
)

func main() {
	var in routeevidence.Input
	if json.NewDecoder(io.LimitReader(os.Stdin, 16<<10)).Decode(&in) != nil {
		fmt.Fprintln(os.Stderr, "routing evidence: invalid metadata")
		os.Exit(1)
	}
	base := os.Getenv("LITELLM_GATEWAY_URL")
	if base == "" {
		base = "http://100.96.121.73:4000/v1"
	}
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	collector := routeevidence.Collector{GatewayURL: base, GatewayKey: gatewayauth.Key(), OpenRouterKey: routeevidence.ProviderKey()}
	if json.NewEncoder(os.Stdout).Encode(collector.Collect(ctx, in)) != nil {
		os.Exit(1)
	}
}
