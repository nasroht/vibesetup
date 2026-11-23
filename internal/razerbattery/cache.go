package razerbattery

import (
	"time"

	"vibesetup/internal/batterycache"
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
	return batterycache.DefaultPath("mouse-battery-cache.json")
}

// LoadCache reads a cached battery reading from disk. Returns nil, nil if not found.
func LoadCache(path string) (*CacheEntry, error) {
	return batterycache.Load[CacheEntry](path)
}

// SaveCache writes the battery cache entry atomically via a temp file in the target directory.
func SaveCache(path string, entry CacheEntry) error {
	return batterycache.Save(path, entry)
}
