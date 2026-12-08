//go:build windows

package komorebianim

import (
	"strings"
	"syscall"
	"unsafe"
)

// AHKAnimOSDMessage is the Win32 message ID handled by komorebi.ahk to display animation preset OSDs.
const AHKAnimOSDMessage = 0x8003

var (
	user32AnimDLL      = syscall.NewLazyDLL("user32.dll")
	procEnumWindows    = user32AnimDLL.NewProc("EnumWindows")
	procGetClassNameW  = user32AnimDLL.NewProc("GetClassNameW")
	procGetWindowTextW = user32AnimDLL.NewProc("GetWindowTextW")
	procPostMessageW   = user32AnimDLL.NewProc("PostMessageW")
)

// NotifyAHK posts AHKAnimOSDMessage (0x8003) with osdCode as wParam to the running
// komorebi.ahk AutoHotkey window. It is best-effort and returns true if posted.
func NotifyAHK(osdCode uint32) bool {
	var targetHwnd uintptr
	cb := syscall.NewCallback(func(hwnd uintptr, _ uintptr) uintptr {
		var clsBuf [256]uint16
		n, _, _ := procGetClassNameW.Call(hwnd, uintptr(unsafe.Pointer(&clsBuf[0])), uintptr(len(clsBuf)))
		if n == 0 {
			return 1
		}
		clsName := syscall.UTF16ToString(clsBuf[:n])
		if clsName != "AutoHotkey" {
			return 1
		}

		var titleBuf [512]uint16
		tn, _, _ := procGetWindowTextW.Call(hwnd, uintptr(unsafe.Pointer(&titleBuf[0])), uintptr(len(titleBuf)))
		if tn == 0 {
			return 1
		}
		title := syscall.UTF16ToString(titleBuf[:tn])
		if strings.Contains(strings.ToLower(title), "komorebi.ahk") {
			targetHwnd = hwnd
			return 0
		}
		return 1
	})

	_, _, _ = procEnumWindows.Call(cb, 0)
	if targetHwnd == 0 {
		return false
	}
	ret, _, _ := procPostMessageW.Call(targetHwnd, AHKAnimOSDMessage, uintptr(osdCode), 0)
	return ret != 0
}
