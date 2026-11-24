//go:build windows

package batteryalert

import (
	"fmt"
	"os"
	"os/exec"
	"runtime"
	"strconv"
	"syscall"
	"unsafe"
)

const (
	pillClassName = "VibeBatteryPillClass"

	wsPopup         = 0x80000000
	wsExTopMost     = 0x00000008
	wsExToolWindow  = 0x00000080
	wsExLayered     = 0x00080000
	wsExNoActivate  = 0x08000000
	swShowNoAct     = 4
	lwaAlpha        = 0x00000002
	maNoActivate    = 3
	spiGetWorkArea  = 0x0030
	idcArrow        = 32512
	logPixelSY      = 90
	fwSemiBold      = 600
	fwBold          = 700
	clearTypeQual   = 5
	transparentMode = 1
	psSolid         = 0
	dtCenter        = 0x00000001
	dtVCenter       = 0x00000004
	dtSingleLine    = 0x00000020
	dtCalcrect      = 0x00000400

	dwmwaWindowCornerPref = 33
	dwmwaBorderColor      = 34
	dwmwcpRound           = 2
	mbIconAsterisk        = 0x00000040

	wmDestroy       = 0x0002
	wmPaint         = 0x000F
	wmClose         = 0x0010
	wmMouseActivate = 0x0021
	wmTimer         = 0x0113
	wmLButtonDown   = 0x0201
	wmRButtonDown   = 0x0204

	createNoWindow  = 0x08000000
	detachedProcess = 0x00000008
)

var (
	user32DLL   = syscall.NewLazyDLL("user32.dll")
	gdi32DLL    = syscall.NewLazyDLL("gdi32.dll")
	dwmapiDLL   = syscall.NewLazyDLL("dwmapi.dll")
	k32PillDLL  = syscall.NewLazyDLL("kernel32.dll")

	procGetModuleHandleW        = k32PillDLL.NewProc("GetModuleHandleW")
	procMulDiv                  = k32PillDLL.NewProc("MulDiv")
	procRegisterClassExW        = user32DLL.NewProc("RegisterClassExW")
	procUnregisterClassW        = user32DLL.NewProc("UnregisterClassW")
	procCreateWindowExW         = user32DLL.NewProc("CreateWindowExW")
	procDestroyWindow           = user32DLL.NewProc("DestroyWindow")
	procShowWindow              = user32DLL.NewProc("ShowWindow")
	procUpdateWindow            = user32DLL.NewProc("UpdateWindow")
	procFindWindowW             = user32DLL.NewProc("FindWindowW")
	procPostMessageW            = user32DLL.NewProc("PostMessageW")
	procPostQuitMessage         = user32DLL.NewProc("PostQuitMessage")
	procDefWindowProcW          = user32DLL.NewProc("DefWindowProcW")
	procGetMessageW             = user32DLL.NewProc("GetMessageW")
	procTranslateMessage        = user32DLL.NewProc("TranslateMessage")
	procDispatchMessageW        = user32DLL.NewProc("DispatchMessageW")
	procSetTimer                = user32DLL.NewProc("SetTimer")
	procKillTimer               = user32DLL.NewProc("KillTimer")
	procBeginPaint              = user32DLL.NewProc("BeginPaint")
	procEndPaint                = user32DLL.NewProc("EndPaint")
	procGetClientRect           = user32DLL.NewProc("GetClientRect")
	procFillRect                = user32DLL.NewProc("FillRect")
	procDrawTextW               = user32DLL.NewProc("DrawTextW")
	procGetDC                   = user32DLL.NewProc("GetDC")
	procReleaseDC               = user32DLL.NewProc("ReleaseDC")
	procLoadCursorW             = user32DLL.NewProc("LoadCursorW")
	procSetLayeredWindowAttrs   = user32DLL.NewProc("SetLayeredWindowAttributes")
	procSystemParametersInfoW   = user32DLL.NewProc("SystemParametersInfoW")
	procMessageBeep             = user32DLL.NewProc("MessageBeep")
	procSetProcessDpiAwareCtx   = user32DLL.NewProc("SetProcessDpiAwarenessContext")
	procCreateSolidBrush        = gdi32DLL.NewProc("CreateSolidBrush")
	procCreatePen               = gdi32DLL.NewProc("CreatePen")
	procCreateFontW             = gdi32DLL.NewProc("CreateFontW")
	procSelectObject            = gdi32DLL.NewProc("SelectObject")
	procDeleteObject            = gdi32DLL.NewProc("DeleteObject")
	procSetBkMode               = gdi32DLL.NewProc("SetBkMode")
	procSetTextColor            = gdi32DLL.NewProc("SetTextColor")
	procGetDeviceCaps           = gdi32DLL.NewProc("GetDeviceCaps")
	procRoundRect               = gdi32DLL.NewProc("RoundRect")
	procDwmSetWindowAttribute   = dwmapiDLL.NewProc("DwmSetWindowAttribute")
)

type wndClassExW struct {
	cbSize        uint32
	style         uint32
	lpfnWndProc   uintptr
	cbClsExtra    int32
	cbWndExtra    int32
	hInstance     uintptr
	hIcon         uintptr
	hCursor       uintptr
	hbrBackground uintptr
	lpszMenuName  *uint16
	lpszClassName *uint16
	hIconSm       uintptr
}

type rect struct {
	left   int32
	top    int32
	right  int32
	bottom int32
}

type point struct {
	x int32
	y int32
}

type msg struct {
	hwnd    uintptr
	message uint32
	wParam  uintptr
	lParam  uintptr
	time    uint32
	pt      point
}

type paintStruct struct {
	hdc         uintptr
	fErase      int32
	rcPaint     rect
	fRestore    int32
	fIncUpdate  int32
	rgbReserved [32]byte
}

// SpawnDetachedPill launches a detached child process running RunPillWindow so the caller exits immediately.
func SpawnDetachedPill(exePath string, spec PillSpec) error {
	if exePath == "" {
		var err error
		exePath, err = os.Executable()
		if err != nil {
			return err
		}
	}

	args := []string{
		"--internal-pill",
		"--pill-text", spec.Text,
		"--pill-accent", spec.AccentHex,
		"--pill-bg", spec.BackgroundHex,
		"--pill-border", strconv.Itoa(int(spec.BorderWidth)),
		"--pill-font", strconv.Itoa(int(spec.FontSizePt)),
		"--pill-alpha", strconv.Itoa(int(spec.Alpha)),
		"--pill-ms", strconv.Itoa(spec.DurationMs),
	}
	if spec.PlayChime {
		args = append(args, "--pill-chime")
	}

	cmd := exec.Command(exePath, args...)
	cmd.SysProcAttr = &syscall.SysProcAttr{
		HideWindow:    true,
		CreationFlags: createNoWindow | detachedProcess,
	}
	return cmd.Start()
}

// RunPillWindow displays a non-activating, top-center Catppuccin floating pill and runs its Win32 message loop.
func RunPillWindow(spec PillSpec) error {
	runtime.LockOSThread()
	defer runtime.UnlockOSThread()

	// Best-effort Per-Monitor V2 DPI awareness (-4) so text scaling stays crisp across displays.
	if procSetProcessDpiAwareCtx.Find() == nil {
		const dpiAwarenessContextPerMonitorAwareV2 = ^uintptr(3)
		_, _, _ = procSetProcessDpiAwareCtx.Call(dpiAwarenessContextPerMonitorAwareV2)
	}

	if spec.BorderWidth <= 0 {
		spec.BorderWidth = 1
	}
	if spec.FontSizePt <= 0 {
		spec.FontSizePt = 10
	}
	if spec.Alpha == 0 {
		spec.Alpha = 220
	}
	if spec.DurationMs <= 0 {
		spec.DurationMs = 3000
	}

	accentR, accentG, accentB, ok := ParseHexColorRGB(spec.AccentHex)
	if !ok {
		accentR, accentG, accentB = 0xE5, 0xC8, 0x90
	}
	accentRef := RGBToColorRef(accentR, accentG, accentB)

	bgR, bgG, bgB, ok := ParseHexColorRGB(spec.BackgroundHex)
	if !ok {
		bgR, bgG, bgB = 0x18, 0x18, 0x25
	}
	bgRef := RGBToColorRef(bgR, bgG, bgB)

	classUTF16, err := syscall.UTF16PtrFromString(pillClassName)
	if err != nil {
		return err
	}
	titleUTF16, err := syscall.UTF16PtrFromString("VibeBatteryAlert")
	if err != nil {
		return err
	}
	textUTF16Slice, err := syscall.UTF16FromString(spec.Text)
	if err != nil {
		return err
	}
	if len(textUTF16Slice) == 0 {
		textUTF16Slice = []uint16{0}
	}
	fontNameUTF16, err := syscall.UTF16PtrFromString("JetBrainsMono Nerd Font")
	if err != nil {
		return err
	}

	// Dismiss any existing pill so alerts replace rather than stack.
	if prevHwnd, _, _ := procFindWindowW.Call(uintptr(unsafe.Pointer(classUTF16)), 0); prevHwnd != 0 {
		_, _, _ = procPostMessageW.Call(prevHwnd, wmClose, 0, 0)
	}

	hInst, _, _ := procGetModuleHandleW.Call(0)
	cursor, _, _ := procLoadCursorW.Call(0, idcArrow)

	bgBrush, _, _ := procCreateSolidBrush.Call(uintptr(bgRef))
	if bgBrush == 0 {
		return fmt.Errorf("CreateSolidBrush failed")
	}
	defer func() { _, _, _ = procDeleteObject.Call(bgBrush) }()

	borderPen, _, _ := procCreatePen.Call(psSolid, uintptr(spec.BorderWidth), uintptr(accentRef))
	if borderPen == 0 {
		return fmt.Errorf("CreatePen failed")
	}
	defer func() { _, _, _ = procDeleteObject.Call(borderPen) }()

	screenDC, _, _ := procGetDC.Call(0)
	dpi := uintptr(96)
	if screenDC != 0 {
		if d, _, _ := procGetDeviceCaps.Call(screenDC, logPixelSY); d > 0 {
			dpi = d
		}
	}
	fontHeight, _, _ := procMulDiv.Call(uintptr(spec.FontSizePt), dpi, 72)
	negHeight := uintptr(-int32(fontHeight))
	weight := uintptr(fwSemiBold)
	if spec.BorderWidth >= 2 {
		weight = fwBold
	}
	hFont, _, _ := procCreateFontW.Call(
		negHeight,
		0, 0, 0,
		weight,
		0, 0, 0,
		1, // DEFAULT_CHARSET
		0, 0,
		clearTypeQual,
		0,
		uintptr(unsafe.Pointer(fontNameUTF16)),
	)
	if hFont != 0 {
		defer func() { _, _, _ = procDeleteObject.Call(hFont) }()
	}

	var calcRect rect
	if screenDC != 0 {
		var oldFont uintptr
		if hFont != 0 {
			oldFont, _, _ = procSelectObject.Call(screenDC, hFont)
		}
		_, _, _ = procDrawTextW.Call(
			screenDC,
			uintptr(unsafe.Pointer(&textUTF16Slice[0])),
			uintptr(len(textUTF16Slice)-1),
			uintptr(unsafe.Pointer(&calcRect)),
			dtCalcrect|dtSingleLine,
		)
		if oldFont != 0 {
			_, _, _ = procSelectObject.Call(screenDC, oldFont)
		}
		_, _, _ = procReleaseDC.Call(0, screenDC)
	}

	textW := calcRect.right - calcRect.left
	textH := calcRect.bottom - calcRect.top
	if textW < 180 {
		textW = 180
	}
	if textH < 18 {
		textH = 18
	}
	pillW := textW + 44
	if pillW < 240 {
		pillW = 240
	}
	pillH := textH + 20

	var work rect
	_, _, _ = procSystemParametersInfoW.Call(spiGetWorkArea, 0, uintptr(unsafe.Pointer(&work)), 0)
	workW := work.right - work.left
	if workW <= 0 {
		workW = 1920
	}
	posX := work.left + (workW-pillW)/2
	posY := work.top + 20

	wndProc := syscall.NewCallback(func(hwnd, uMsg, wParam, lParam uintptr) uintptr {
		switch uMsg {
		case wmMouseActivate:
			return maNoActivate
		case wmLButtonDown, wmRButtonDown, wmTimer, wmClose:
			_, _, _ = procKillTimer.Call(hwnd, 1)
			_, _, _ = procDestroyWindow.Call(hwnd)
			return 0
		case wmDestroy:
			_, _, _ = procPostQuitMessage.Call(0)
			return 0
		case wmPaint:
			var ps paintStruct
			hdc, _, _ := procBeginPaint.Call(hwnd, uintptr(unsafe.Pointer(&ps)))
			if hdc != 0 {
				var client rect
				_, _, _ = procGetClientRect.Call(hwnd, uintptr(unsafe.Pointer(&client)))
				_, _, _ = procFillRect.Call(hdc, uintptr(unsafe.Pointer(&client)), bgBrush)

				oldBrush, _, _ := procSelectObject.Call(hdc, bgBrush)
				oldPen, _, _ := procSelectObject.Call(hdc, borderPen)
				inset := spec.BorderWidth / 2
				_, _, _ = procRoundRect.Call(
					hdc,
					uintptr(inset),
					uintptr(inset),
					uintptr(client.right-inset),
					uintptr(client.bottom-inset),
					14,
					14,
				)
				_, _, _ = procSelectObject.Call(hdc, oldPen)
				_, _, _ = procSelectObject.Call(hdc, oldBrush)

				var oldFont uintptr
				if hFont != 0 {
					oldFont, _, _ = procSelectObject.Call(hdc, hFont)
				}
				_, _, _ = procSetBkMode.Call(hdc, transparentMode)
				_, _, _ = procSetTextColor.Call(hdc, uintptr(accentRef))
				_, _, _ = procDrawTextW.Call(
					hdc,
					uintptr(unsafe.Pointer(&textUTF16Slice[0])),
					uintptr(len(textUTF16Slice)-1),
					uintptr(unsafe.Pointer(&client)),
					dtCenter|dtVCenter|dtSingleLine,
				)
				if oldFont != 0 {
					_, _, _ = procSelectObject.Call(hdc, oldFont)
				}
				_, _, _ = procEndPaint.Call(hwnd, uintptr(unsafe.Pointer(&ps)))
			}
			return 0
		default:
			ret, _, _ := procDefWindowProcW.Call(hwnd, uMsg, wParam, lParam)
			return ret
		}
	})

	wc := wndClassExW{
		cbSize:        uint32(unsafe.Sizeof(wndClassExW{})),
		lpfnWndProc:   wndProc,
		hInstance:     hInst,
		hCursor:       cursor,
		hbrBackground: bgBrush,
		lpszClassName: classUTF16,
	}
	atom, _, regErr := procRegisterClassExW.Call(uintptr(unsafe.Pointer(&wc)))
	if atom == 0 {
		return fmt.Errorf("RegisterClassExW failed: %w", regErr)
	}
	defer func() { _, _, _ = procUnregisterClassW.Call(uintptr(unsafe.Pointer(classUTF16)), hInst) }()

	hwnd, _, createErr := procCreateWindowExW.Call(
		wsExTopMost|wsExToolWindow|wsExNoActivate|wsExLayered,
		uintptr(unsafe.Pointer(classUTF16)),
		uintptr(unsafe.Pointer(titleUTF16)),
		wsPopup,
		uintptr(posX),
		uintptr(posY),
		uintptr(pillW),
		uintptr(pillH),
		0, 0, hInst, 0,
	)
	if hwnd == 0 {
		return fmt.Errorf("CreateWindowExW failed: %w", createErr)
	}

	if procDwmSetWindowAttribute.Find() == nil {
		cornerPref := uint32(dwmwcpRound)
		_, _, _ = procDwmSetWindowAttribute.Call(hwnd, dwmwaWindowCornerPref, uintptr(unsafe.Pointer(&cornerPref)), 4)
		borderCol := accentRef
		_, _, _ = procDwmSetWindowAttribute.Call(hwnd, dwmwaBorderColor, uintptr(unsafe.Pointer(&borderCol)), 4)
	}

	_, _, _ = procSetLayeredWindowAttrs.Call(hwnd, 0, uintptr(spec.Alpha), lwaAlpha)
	_, _, _ = procShowWindow.Call(hwnd, swShowNoAct)
	_, _, _ = procUpdateWindow.Call(hwnd)

	if spec.PlayChime {
		_, _, _ = procMessageBeep.Call(mbIconAsterisk)
	}

	_, _, _ = procSetTimer.Call(hwnd, 1, uintptr(spec.DurationMs), 0)

	var m msg
	for {
		ret, _, _ := procGetMessageW.Call(uintptr(unsafe.Pointer(&m)), 0, 0, 0)
		if int32(ret) <= 0 {
			break
		}
		_, _, _ = procTranslateMessage.Call(uintptr(unsafe.Pointer(&m)))
		_, _, _ = procDispatchMessageW.Call(uintptr(unsafe.Pointer(&m)))
	}
	return nil
}
