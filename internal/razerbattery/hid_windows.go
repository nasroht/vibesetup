//go:build windows

package razerbattery

import (
	"time"

	"vibesetup/internal/winhid"
)

type windowsHIDTransport struct{}

// NewPlatformTransport returns a pure-Go Win32 HID transport backed by internal/winhid.
func NewPlatformTransport() (Transport, error) {
	return &windowsHIDTransport{}, nil
}

func (t *windowsHIDTransport) EnumerateRazer() ([]HIDDevice, error) {
	infos, err := winhid.EnumerateByVID(RazerVendorID)
	if err != nil {
		return nil, err
	}
	results := make([]HIDDevice, 0, len(infos))
	for _, info := range infos {
		results = append(results, HIDDevice{
			Path:                info.Path,
			VID:                 info.VID,
			PID:                 info.PID,
			FeatureReportLength: info.FeatureReportLength,
		})
	}
	return results, nil
}

func (t *windowsHIDTransport) Exchange(path string, req [WindowsReportLength]byte, wait time.Duration) ([WindowsReportLength]byte, error) {
	var resp [WindowsReportLength]byte

	handle, err := winhid.Open(path, winhid.AccessNone, false)
	if err != nil {
		return resp, err
	}
	defer winhid.Close(handle)

	if err := winhid.SetFeature(handle, req[:]); err != nil {
		return resp, err
	}

	if wait > 0 {
		time.Sleep(wait)
	}

	resp[0] = 0x00
	if err := winhid.GetFeature(handle, resp[:]); err != nil {
		return resp, err
	}

	return resp, nil
}
