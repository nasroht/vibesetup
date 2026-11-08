package routeevidence

import (
	"bufio"
	"os"
	"path/filepath"
	"strings"
)

// ProviderKey resolves an existing owner credential. It never creates or copies
// credentials, and clients without this credential keep gateway attribution.
func ProviderKey() string {
	if key := os.Getenv("OPENROUTER_API_KEY"); key != "" {
		return key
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
		if ok && strings.TrimSpace(name) == "OPENROUTER_API_KEY" {
			return strings.Trim(strings.TrimSpace(value), "\"'")
		}
	}
	return ""
}
