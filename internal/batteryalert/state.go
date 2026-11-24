package batteryalert

import (
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"time"
)

// DeviceAlertState tracks active low-battery alert progression for a single peripheral.
type DeviceAlertState struct {
	Active      bool      `json:"active"`
	FirstLowAt  time.Time `json:"first_low_at,omitempty"`
	LastAlertAt time.Time `json:"last_alert_at,omitempty"`
	LastStage   int       `json:"last_stage"`
	LastPercent int       `json:"last_percent"`
}

// DefaultDeviceStatePath returns a race-free per-device state file path so concurrent
// YASB widgets (mouse, keyboard) never overwrite each other's alert state.
func DefaultDeviceStatePath(deviceKey string) string {
	safeKey := sanitizeDeviceKey(deviceKey)
	if localAppData := os.Getenv("LOCALAPPDATA"); localAppData != "" {
		return filepath.Join(localAppData, "vibesetup", fmt.Sprintf("battery-alert-%s.json", safeKey))
	}
	return filepath.Join(os.TempDir(), fmt.Sprintf("vibesetup-battery-alert-%s.json", safeKey))
}

// LoadDeviceState reads a single device's alert state from disk. Returns zero state if missing.
func LoadDeviceState(path string) (DeviceAlertState, error) {
	if path == "" {
		return DeviceAlertState{}, nil
	}
	data, err := os.ReadFile(path)
	if err != nil {
		if errors.Is(err, os.ErrNotExist) {
			return DeviceAlertState{}, nil
		}
		return DeviceAlertState{}, err
	}
	var state DeviceAlertState
	if err := json.Unmarshal(data, &state); err != nil {
		return DeviceAlertState{}, err
	}
	return state, nil
}

// SaveDeviceState writes a single device's alert state atomically via a temp file.
func SaveDeviceState(path string, state DeviceAlertState) error {
	if path == "" {
		return nil
	}
	dir := filepath.Dir(path)
	if err := os.MkdirAll(dir, 0o755); err != nil {
		return err
	}
	payload, err := json.Marshal(state)
	if err != nil {
		return err
	}

	tmp, err := os.CreateTemp(dir, "battery-alert-*.tmp")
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

func sanitizeDeviceKey(key string) string {
	var b strings.Builder
	for _, r := range strings.ToLower(strings.TrimSpace(key)) {
		if (r >= 'a' && r <= 'z') || (r >= '0' && r <= '9') || r == '-' || r == '_' {
			b.WriteRune(r)
		}
	}
	if b.Len() == 0 {
		return "device"
	}
	return b.String()
}
