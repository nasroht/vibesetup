package keychronbattery

import (
	"time"

	"vibesetup/internal/batterycache"
)

// CacheEntry persists the last valid battery reading and spike-suppression state.
type CacheEntry struct {
	Device         string         `json:"device"`
	Mode           ConnectionMode `json:"mode"`
	Percent        int            `json:"percent"`
	RawPercent     int            `json:"raw_percent"`
	VoltageMV      uint16         `json:"voltage_mv"`
	Charging       ChargingState  `json:"charging"`
	PendingPercent int            `json:"pending_percent"`
	UpdatedAt      time.Time      `json:"updated_at"`
}

// DefaultCachePath returns the per-user local cache path for keyboard battery readings.
func DefaultCachePath() string {
	return batterycache.DefaultPath("keyboard-battery-cache.json")
}

// LoadCache reads a cached keyboard battery reading from disk. Returns nil, nil if not found.
func LoadCache(path string) (*CacheEntry, error) {
	return batterycache.Load[CacheEntry](path)
}

// SaveCache writes the keyboard battery cache entry atomically via a temp file.
func SaveCache(path string, entry CacheEntry) error {
	return batterycache.Save(path, entry)
}
