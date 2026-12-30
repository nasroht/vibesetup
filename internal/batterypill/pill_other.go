//go:build !windows

package batterypill

import (
	"errors"
	"time"
)

// Config configures the taskbar battery pill runtime.
type Config struct {
	Interval     time.Duration
	LowThreshold int
	TestToast    bool
}

// Run starts the taskbar battery pill event loop (supported on Windows only).
func Run(cfg Config) error {
	return errors.New("vibe-battery-pill is only supported on Windows")
}
