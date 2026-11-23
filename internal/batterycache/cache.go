package batterycache

import (
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"time"
)

// DefaultPath returns the per-user local cache path for a named battery cache file.
func DefaultPath(filename string) string {
	if localAppData := os.Getenv("LOCALAPPDATA"); localAppData != "" {
		return filepath.Join(localAppData, "vibesetup", filename)
	}
	return filepath.Join(os.TempDir(), "vibesetup-"+filename)
}

// Load reads a JSON cache entry from disk. Returns nil, nil when the file does not exist.
func Load[T any](path string) (*T, error) {
	if path == "" {
		return nil, nil
	}
	data, err := os.ReadFile(path)
	if err != nil {
		if errors.Is(err, os.ErrNotExist) {
			return nil, nil
		}
		return nil, err
	}
	var entry T
	if err := json.Unmarshal(data, &entry); err != nil {
		return nil, err
	}
	return &entry, nil
}

// Save writes a JSON cache entry atomically via a temp file in the target directory.
func Save[T any](path string, entry T) error {
	if path == "" {
		return nil
	}
	dir := filepath.Dir(path)
	if err := os.MkdirAll(dir, 0o755); err != nil {
		return err
	}
	payload, err := json.Marshal(entry)
	if err != nil {
		return err
	}

	tmp, err := os.CreateTemp(dir, "battery-cache-*.tmp")
	if err != nil {
		return err
	}
	tmpPath := tmp.Name()
	cleanup := true
	defer func() {
		if cleanup {
			_ = os.Remove(tmpPath)
		}
	}()

	if _, err := tmp.Write(payload); err != nil {
		_ = tmp.Close()
		return err
	}
	if err := tmp.Close(); err != nil {
		return err
	}

	if err := os.Rename(tmpPath, path); err != nil {
		// Windows os.Rename may fail if an existing file is locked or read-only.
		_ = os.Remove(path)
		if err2 := os.Rename(tmpPath, path); err2 != nil {
			if err3 := os.WriteFile(path, payload, 0o600); err3 != nil {
				return err2
			}
			return nil
		}
	}
	cleanup = false
	return nil
}

// FormatDurationShort formats a duration concisely for status bar tooltips and details.
func FormatDurationShort(d time.Duration) string {
	if d < time.Minute {
		return "<1m"
	}
	mins := int(d.Minutes())
	if mins < 60 {
		return fmt.Sprintf("%dm", mins)
	}
	hours := mins / 60
	rem := mins % 60
	if rem == 0 {
		return fmt.Sprintf("%dh", hours)
	}
	return fmt.Sprintf("%dh%dm", hours, rem)
}
