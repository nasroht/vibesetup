//go:build !windows

package winhid

import "time"

// EnumerateByVID is unsupported on non-Windows hosts.
func EnumerateByVID(_ uint16) ([]DeviceInfo, error) {
	return nil, ErrUnsupportedPlatform
}

// Open is unsupported on non-Windows hosts.
func Open(_ string, _ uint32, _ bool) (Handle, error) {
	return InvalidHandle, ErrUnsupportedPlatform
}

// Close is a no-op on non-Windows hosts.
func Close(_ Handle) {}

// SetFeature is unsupported on non-Windows hosts.
func SetFeature(_ Handle, _ []byte) error {
	return ErrUnsupportedPlatform
}

// GetFeature is unsupported on non-Windows hosts.
func GetFeature(_ Handle, _ []byte) error {
	return ErrUnsupportedPlatform
}

// FlushInput is unsupported on non-Windows hosts.
func FlushInput(_ Handle) error {
	return ErrUnsupportedPlatform
}

// WriteReport is unsupported on non-Windows hosts.
func WriteReport(_ Handle, _ []byte, _ time.Duration) error {
	return ErrUnsupportedPlatform
}

// ReadReport is unsupported on non-Windows hosts.
func ReadReport(_ Handle, _ []byte, _ time.Duration) (int, error) {
	return 0, ErrUnsupportedPlatform
}
