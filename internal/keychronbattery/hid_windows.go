//go:build windows

package keychronbattery

import (
	"time"

	"vibesetup/internal/winhid"
)

type windowsHIDTransport struct{}

// NewPlatformTransport returns a pure-Go Win32 HID transport backed by internal/winhid.
func NewPlatformTransport() (Transport, error) {
	return &windowsHIDTransport{}, nil
}

func (t *windowsHIDTransport) EnumerateKeychron() ([]HIDDevice, error) {
	infos, err := winhid.EnumerateByVID(KeychronVendorID)
	if err != nil {
		return nil, err
	}
	results := make([]HIDDevice, 0, len(infos))
	for _, info := range infos {
		results = append(results, HIDDevice{
			Path:               info.Path,
			VID:                info.VID,
			PID:                info.PID,
			UsagePage:          info.UsagePage,
			Usage:              info.Usage,
			InputReportLength:  info.InputReportLength,
			OutputReportLength: info.OutputReportLength,
		})
	}
	return results, nil
}

func (t *windowsHIDTransport) QueryWired(path string, req [WindowsReportLength]byte, timeout time.Duration) ([WindowsReportLength]byte, error) {
	var resp [WindowsReportLength]byte

	handle, err := winhid.Open(path, winhid.AccessRead|winhid.AccessWrite, true)
	if err != nil {
		return resp, err
	}
	defer winhid.Close(handle)

	_ = winhid.FlushInput(handle)

	deadline := time.Now().Add(timeout)
	if err := winhid.WriteReport(handle, req[:], timeout); err != nil {
		return resp, err
	}

	for {
		rem := time.Until(deadline)
		if rem <= 0 {
			return resp, winhid.ErrTimeout
		}

		var buf [WindowsReportLength]byte
		n, err := winhid.ReadReport(handle, buf[:], rem)
		if err != nil {
			return resp, err
		}
		if n >= WindowsReportLength && buf[0] == 0x00 && (buf[1] == CmdGetBattery || buf[1] == CmdUnsupported) {
			return buf, nil
		}
	}
}

func (t *windowsHIDTransport) ListenDongle(path string, timeout time.Duration) ([WindowsReportLength]byte, error) {
	var resp [WindowsReportLength]byte

	// Read-only open remains shareable with Keychron Launcher / other HID readers.
	handle, err := winhid.Open(path, winhid.AccessRead, true)
	if err != nil {
		return resp, err
	}
	defer winhid.Close(handle)

	deadline := time.Now().Add(timeout)
	for {
		rem := time.Until(deadline)
		if rem <= 0 {
			return resp, winhid.ErrTimeout
		}

		var buf [WindowsReportLength]byte
		n, err := winhid.ReadReport(handle, buf[:], rem)
		if err != nil {
			return resp, err
		}
		if n >= WindowsReportLength && buf[0] == 0x00 && buf[1] == CmdGetBattery {
			return buf, nil
		}
	}
}
