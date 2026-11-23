package winhid

import "errors"

// Handle represents an opaque OS handle to an opened HID interface.
type Handle uintptr

// InvalidHandle represents an invalid Win32 file/device handle.
const InvalidHandle Handle = ^Handle(0)

// Access flags for opening HID interfaces.
const (
	AccessNone  uint32 = 0
	AccessRead  uint32 = 0x80000000
	AccessWrite uint32 = 0x40000000
)

var (
	// ErrTimeout indicates an overlapped HID read or write exceeded its timeout.
	ErrTimeout = errors.New("HID I/O timed out")
	// ErrUnsupportedPlatform indicates Win32 HID operations are unavailable on this OS.
	ErrUnsupportedPlatform = errors.New("Win32 HID transport is only supported on Windows")
)

// DeviceInfo describes a present HID interface and its HID descriptor capabilities.
type DeviceInfo struct {
	Path                string
	VID                 uint16
	PID                 uint16
	VersionNumber       uint16
	UsagePage           uint16
	Usage               uint16
	InputReportLength   uint16
	OutputReportLength  uint16
	FeatureReportLength uint16
}
