//go:build !windows

package razerbattery

import "errors"

// NewPlatformTransport is unsupported on non-Windows hosts.
func NewPlatformTransport() (Transport, error) {
	return nil, errors.New("razerbattery HID transport is only supported on Windows")
}
