// Package gatewayauth reads gateway credentials without putting them in arguments.
package gatewayauth

import (
	"bufio"
	"os"
	"path/filepath"
	"strings"
)

func Key() string {
	for _, name := range []string{"VIBE_GATEWAY_KEY", "LITELLM_API_KEY"} {
		if value := os.Getenv(name); value != "" && value != "litellm-local" {
			return value
		}
	}
	home, err := os.UserHomeDir()
	if err != nil {
		return ""
	}
	f, err := os.Open(filepath.Join(home, ".config", "vibesetup", "secrets.env"))
	if err != nil {
		return ""
	}
	defer f.Close()
	scan := bufio.NewScanner(f)
	for scan.Scan() {
		line := strings.TrimSpace(strings.TrimPrefix(strings.TrimSpace(scan.Text()), "export "))
		name, value, ok := strings.Cut(line, "=")
		if ok && (strings.TrimSpace(name) == "LITELLM_API_KEY" || strings.TrimSpace(name) == "VIBE_GATEWAY_KEY") {
			return strings.Trim(strings.TrimSpace(value), "\"'")
		}
	}
	return ""
}
