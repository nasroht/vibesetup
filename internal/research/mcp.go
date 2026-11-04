package research

import (
	"bufio"
	"context"
	"encoding/json"
	"errors"
	"io"
	"os/exec"
	"strings"
)

// Tavily starts only the explicitly configured local MCP bridge. The child resolves
// credentials through its existing secure stores; secrets never enter command args.
func Tavily(ctx context.Context, python, bridge, query string) (string, error) {
	cmd := exec.CommandContext(ctx, python, bridge)
	in, err := cmd.StdinPipe()
	if err != nil {
		return "", err
	}
	out, err := cmd.StdoutPipe()
	if err != nil {
		return "", err
	}
	cmd.Stderr = io.Discard
	if err = cmd.Start(); err != nil {
		return "", errors.New("could not start Tavily MCP bridge")
	}
	defer func() { in.Close(); cmd.Wait() }()
	enc := json.NewEncoder(in)
	scan := bufio.NewScanner(out)
	scan.Buffer(make([]byte, 4096), 2<<20)
	rpc := func(id int, method string, params any) (json.RawMessage, error) {
		if err := enc.Encode(map[string]any{"jsonrpc": "2.0", "id": id, "method": method, "params": params}); err != nil {
			return nil, errors.New("MCP write failed")
		}
		for scan.Scan() {
			var reply struct {
				ID     int             `json:"id"`
				Result json.RawMessage `json:"result"`
				Error  json.RawMessage `json:"error"`
			}
			if json.Unmarshal(scan.Bytes(), &reply) == nil && reply.ID == id {
				if len(reply.Error) > 0 {
					return nil, errors.New("MCP returned an error")
				}
				return reply.Result, nil
			}
		}
		return nil, errors.New("MCP closed before replying")
	}
	if _, err = rpc(1, "initialize", map[string]any{"protocolVersion": "2024-11-05", "capabilities": map[string]any{}, "clientInfo": map[string]string{"name": "vibe-research", "version": "1"}}); err != nil {
		return "", err
	}
	if err = enc.Encode(map[string]any{"jsonrpc": "2.0", "method": "notifications/initialized"}); err != nil {
		return "", err
	}
	raw, err := rpc(2, "tools/call", map[string]any{"name": "tavily_search", "arguments": map[string]any{"query": query, "search_depth": "basic", "max_results": 5}})
	if err != nil {
		return "", err
	}
	var reply struct {
		IsError bool `json:"isError"`
		Content []struct {
			Type string `json:"type"`
			Text string `json:"text"`
		} `json:"content"`
	}
	if json.Unmarshal(raw, &reply) != nil || reply.IsError {
		return "", errors.New("Tavily MCP search failed")
	}
	var parts []string
	for _, item := range reply.Content {
		if item.Type == "text" {
			parts = append(parts, item.Text)
		}
	}
	text := strings.Join(parts, "\n")
	if strings.HasPrefix(text, "Error:") {
		return "", errors.New("Tavily MCP search unavailable")
	}
	return text, nil
}
