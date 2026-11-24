//go:build !windows

package batteryalert

import "errors"

// SpawnDetachedPill is a no-op stub on non-Windows hosts.
func SpawnDetachedPill(_ string, _ PillSpec) error {
	return nil
}

// RunPillWindow is only supported on Windows.
func RunPillWindow(_ PillSpec) error {
	return errors.New("batteryalert floating pill window is only supported on Windows")
}
