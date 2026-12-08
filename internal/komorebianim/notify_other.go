//go:build !windows

package komorebianim

// AHKAnimOSDMessage is the Win32 message ID handled by komorebi.ahk to display animation preset OSDs.
const AHKAnimOSDMessage = 0x8003

// NotifyAHK is a no-op outside Windows.
func NotifyAHK(osdCode uint32) bool {
	_ = osdCode
	return false
}
