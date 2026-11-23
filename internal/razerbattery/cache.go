package razerbattery

import (
	"encoding/json"
	"errors"
	"os"
	"path/filepath"
	"time"
)

// CacheEntry persists the last valid battery reading so wireless sleep states
// do not cause the bar to flash 0% or "--".
type CacheEntry struct {
	Device     string         `json:"device"`
	Mode       ConnectionMode `json:"mode"`
	Percent    int            `json:"percent"`
	RawBattery int            `json:"raw_battery"`
	Charging   bool           `json:"charging"`
	UpdatedAt  time.Time      `json:"updated_at"`
}

// DefaultCachePath returns the per-user local cache path for battery readings.
func DefaultCachePath() string {
	if localAppData := os.Getenv("LOCALAPPDATA"); localAppData != "" {
		return filepath.Join(localAppData, "vibesetup", "mouse-battery-cache.json")
	}
	return filepath.Join(os.TempDir(), "vibesetup-mouse-battery-cache.json")
}

// LoadCache reads a cached battery reading from disk. Returns nil, nil if not found.
func LoadCache(path string) (*CacheEntry, error) {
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
	var entry CacheEntry
	if err := json.Unmarshal(data, &entry); err != nil {
		return nil, err
	}
	return &entry, nil
}

// SaveCache writes the battery cache entry atomically via a temp file in the target directory.
func SaveCache(path string, entry CacheEntry) error {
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

	tmp, err := os.CreateTemp(dir, "mouse-battery-*.tmp")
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
