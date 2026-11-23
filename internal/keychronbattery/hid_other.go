//go:build !windows

package keychronbattery

import "vibesetup/internal/winhid"

// NewPlatformTransport is unsupported on non-Windows hosts.
func NewPlatformTransport() (Transport, error) {
	return nil, winhid.ErrUnsupportedPlatform
}
