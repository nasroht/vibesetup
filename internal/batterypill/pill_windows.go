//go:build windows

package batterypill

import (
	"fmt"
	"runtime"
	"strings"
	"sync"
	"sync/atomic"
	"syscall"
	"time"
	"unsafe"
)

const (
	taskbarHostClassName = "VibeBatteryTaskbarHostClass"
	taskbarPillClassName = "VibeBatteryTaskbarPillClass"

	wsPopup        = 0x80000000
	wsChild        = 0x40000000
	wsClipSiblings = 0x04000000
	wsExTopMost    = 0x00000008
	wsExToolWindow = 0x00000080
	wsExLayered    = 0x00080000
	wsExNoActivate = 0x08000000

	swHide           = 0
	swShowNoActivate = 4
	swpNoSize        = 0x0001
	swpNoMove        = 0x0002
	swpNoActivate    = 0x0010
	hwndTop          = 0
	hwndTopMost      = ^uintptr(0) // (HWND)-1

	ulwAlpha    = 0x00000002
	acSrcOver   = 0x00
	acSrcAlpha  = 0x01
	dibRGBColor = 0
	biRGB       = 0

	idcArrow        = 32512
	idiApplication  = 32512
	logPixelSY      = 90
	fwNormal        = 400
	antialiasedQual = 4
	transparentBk   = 1
	dtSingleLine    = 0x00000020
	dtCalcrect      = 0x00000400
	dtNoPrefix      = 0x00000800
	maNoActivate    = 3

	wmDestroy       = 0x0002
	wmClose         = 0x0010
	wmMouseActivate = 0x0021
	wmDisplayChange = 0x007E
	wmTimer         = 0x0113
	wmCommand       = 0x0111
	wmMouseMove     = 0x0200
	wmLButtonUp     = 0x0202
	wmRButtonUp     = 0x0205
	wmMouseLeave    = 0x02A3
	wmApp           = 0x8000
	wmSnapshotReady = wmApp + 1
	wmTrayCallback  = wmApp + 2

	tmeLeave = 0x00000002

	timerSyncID     = 1
	timerSyncMillis = 500

	// Tray icon constants.
	nimAdd        = 0x00000000
	nimModify     = 0x00000001
	nimDelete     = 0x00000002
	nimSetVersion = 0x00000004
	notifyVer4    = 4
	nifMessage    = 0x00000001
	nifIcon       = 0x00000002
	nifTip        = 0x00000004
	nifInfo       = 0x00000010
	niifWarning   = 0x00000002

	// Context menu commands.
	cmdRefreshNow = 1001
	cmdTestToast  = 1002
	cmdExitApp    = 1003
	mfString      = 0x00000000
	tpmRightBtn   = 0x0002

	// Tooltip constants.
	ttsAlwaysTip   = 0x01
	ttsNoPrefix    = 0x02
	ttfIdIsHwnd    = 0x0001
	ttfSubclass    = 0x0010
	ttmAddToolW    = 0x0432
	ttmUpdateTipW  = 0x0439
	ttmSetMaxWidth = 0x0418

	// Fullscreen query states.
	qunsBusy          = 2
	qunsD3DFullscreen = 3
	qunsPresentation  = 4

	hkeyCurrentUser = 0x80000001
	keyRead         = 0x20019
	regDword        = 4
)

var (
	user32   = syscall.NewLazyDLL("user32.dll")
	gdi32    = syscall.NewLazyDLL("gdi32.dll")
	kernel32 = syscall.NewLazyDLL("kernel32.dll")
	shell32  = syscall.NewLazyDLL("shell32.dll")
	advapi32 = syscall.NewLazyDLL("advapi32.dll")

	pGetModuleHandleW       = kernel32.NewProc("GetModuleHandleW")
	pMulDiv                 = kernel32.NewProc("MulDiv")
	pRegisterClassExW       = user32.NewProc("RegisterClassExW")
	pUnregisterClassW       = user32.NewProc("UnregisterClassW")
	pCreateWindowExW        = user32.NewProc("CreateWindowExW")
	pDestroyWindow          = user32.NewProc("DestroyWindow")
	pShowWindow             = user32.NewProc("ShowWindow")
	pSetWindowPos           = user32.NewProc("SetWindowPos")
	pFindWindowW            = user32.NewProc("FindWindowW")
	pFindWindowExW          = user32.NewProc("FindWindowExW")
	pGetWindowRect          = user32.NewProc("GetWindowRect")
	pIsWindow               = user32.NewProc("IsWindow")
	pIsWindowVisible        = user32.NewProc("IsWindowVisible")
	pGetParent              = user32.NewProc("GetParent")
	pGetDpiForWindow        = user32.NewProc("GetDpiForWindow")
	pPostMessageW           = user32.NewProc("PostMessageW")
	pSendMessageW           = user32.NewProc("SendMessageW")
	pPostQuitMessage        = user32.NewProc("PostQuitMessage")
	pDefWindowProcW         = user32.NewProc("DefWindowProcW")
	pGetMessageW            = user32.NewProc("GetMessageW")
	pTranslateMessage       = user32.NewProc("TranslateMessage")
	pDispatchMessageW       = user32.NewProc("DispatchMessageW")
	pSetTimer               = user32.NewProc("SetTimer")
	pKillTimer              = user32.NewProc("KillTimer")
	pGetDC                  = user32.NewProc("GetDC")
	pReleaseDC              = user32.NewProc("ReleaseDC")
	pLoadCursorW            = user32.NewProc("LoadCursorW")
	pLoadIconW              = user32.NewProc("LoadIconW")
	pUpdateLayeredWindow    = user32.NewProc("UpdateLayeredWindow")
	pTrackMouseEvent        = user32.NewProc("TrackMouseEvent")
	pGetCursorPos           = user32.NewProc("GetCursorPos")
	pSetForegroundWindow    = user32.NewProc("SetForegroundWindow")
	pCreatePopupMenu        = user32.NewProc("CreatePopupMenu")
	pAppendMenuW            = user32.NewProc("AppendMenuW")
	pTrackPopupMenu         = user32.NewProc("TrackPopupMenu")
	pDestroyMenu            = user32.NewProc("DestroyMenu")
	pDrawTextW              = user32.NewProc("DrawTextW")
	pRegisterWindowMessageW = user32.NewProc("RegisterWindowMessageW")
	pSetProcessDpiAwareCtx  = user32.NewProc("SetProcessDpiAwarenessContext")

	pCreateCompatibleDC = gdi32.NewProc("CreateCompatibleDC")
	pDeleteDC           = gdi32.NewProc("DeleteDC")
	pCreateDIBSection   = gdi32.NewProc("CreateDIBSection")
	pCreateFontW        = gdi32.NewProc("CreateFontW")
	pSelectObject       = gdi32.NewProc("SelectObject")
	pDeleteObject       = gdi32.NewProc("DeleteObject")
	pSetBkMode          = gdi32.NewProc("SetBkMode")
	pSetTextColor       = gdi32.NewProc("SetTextColor")
	pGetDeviceCaps      = gdi32.NewProc("GetDeviceCaps")
	pGdiFlush           = gdi32.NewProc("GdiFlush")

	pShellNotifyIconW             = shell32.NewProc("Shell_NotifyIconW")
	pSHQueryUserNotificationState = shell32.NewProc("SHQueryUserNotificationState")

	pRegOpenKeyExW    = advapi32.NewProc("RegOpenKeyExW")
	pRegQueryValueExW = advapi32.NewProc("RegQueryValueExW")
	pRegCloseKey      = advapi32.NewProc("RegCloseKey")
)

// Config configures the taskbar battery pill runtime.
type Config struct {
	Interval     time.Duration
	LowThreshold int
	TestToast    bool
}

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

type winRect struct {
	left   int32
	top    int32
	right  int32
	bottom int32
}

type point struct {
	x int32
	y int32
}

type sizeStruct struct {
	cx int32
	cy int32
}

type msgStruct struct {
	hwnd    uintptr
	message uint32
	wParam  uintptr
	lParam  uintptr
	time    uint32
	pt      point
}

type blendFunction struct {
	blendOp             byte
	blendFlags          byte
	sourceConstantAlpha byte
	alphaFormat         byte
}

type bitmapInfoHeader struct {
	biSize          uint32
	biWidth         int32
	biHeight        int32
	biPlanes        uint16
	biBitCount      uint16
	biCompression   uint32
	biSizeImage     uint32
	biXPelsPerMeter int32
	biYPelsPerMeter int32
	biClrUsed       uint32
	biClrImportant  uint32
}

type trackMouseEventStruct struct {
	cbSize      uint32
	dwFlags     uint32
	hwndTrack   uintptr
	dwHoverTime uint32
}

type toolInfoW struct {
	cbSize     uint32
	uFlags     uint32
	hwnd       uintptr
	uId        uintptr
	rect       winRect
	hinst      uintptr
	lpszText   *uint16
	lParam     uintptr
	lpReserved uintptr
}

type guidStruct struct {
	data1 uint32
	data2 uint16
	data3 uint16
	data4 [8]byte
}

type notifyIconDataW struct {
	cbSize           uint32
	hWnd             uintptr
	uID              uint32
	uFlags           uint32
	uCallbackMessage uint32
	hIcon            uintptr
	szTip            [128]uint16
	dwState          uint32
	dwStateMask      uint32
	szInfo           [256]uint16
	uTimeoutOrVer    uint32
	szInfoTitle      [64]uint16
	dwInfoFlags      uint32
	guidItem         guidStruct
	hBalloonIcon     uintptr
}

type pillApp struct {
	cfg            Config
	hostHwnd       uintptr
	pillHwnd       uintptr
	tooltipHwnd    uintptr
	pillClassUTF16 *uint16
	pillTitleUTF16 *uint16
	embedded       bool
	parentHwnd     uintptr

	hInst          uintptr
	trayIcon       uintptr
	trayAdded      bool
	taskbarCreated uint32

	tracker *AlertTracker

	mu        sync.Mutex
	latest    Snapshot
	displayed Snapshot
	hover     bool
	darkMode  bool
	visible   bool
	lastRect  Rect
	lastDPI   uint32
	polling   atomic.Bool
	pollReqCh chan struct{}
}

// Run starts the Windows 11 taskbar-embedded battery pill and native 15% toast notifier.
func Run(cfg Config) error {
	if cfg.Interval <= 0 {
		cfg.Interval = 60 * time.Second
	}
	if cfg.LowThreshold <= 0 {
		cfg.LowThreshold = 15
	}

	runtime.LockOSThread()
	defer runtime.UnlockOSThread()

	if pSetProcessDpiAwareCtx.Find() == nil {
		const perMonitorV2 = ^uintptr(3)
		_, _, _ = pSetProcessDpiAwareCtx.Call(perMonitorV2)
	}

	hostClassUTF16, err := syscall.UTF16PtrFromString(taskbarHostClassName)
	if err != nil {
		return err
	}
	hostTitleUTF16, err := syscall.UTF16PtrFromString("VibeBatteryHost")
	if err != nil {
		return err
	}
	pillClassUTF16, err := syscall.UTF16PtrFromString(taskbarPillClassName)
	if err != nil {
		return err
	}
	pillTitleUTF16, err := syscall.UTF16PtrFromString("VibeBatteryPill")
	if err != nil {
		return err
	}

	// Replace any previous instance cleanly (both current host class and legacy standalone class).
	closedPrev := false
	if prevHost, _, _ := pFindWindowW.Call(uintptr(unsafe.Pointer(hostClassUTF16)), 0); prevHost != 0 {
		_, _, _ = pPostMessageW.Call(prevHost, wmClose, 0, 0)
		closedPrev = true
	}
	if prevLegacy, _, _ := pFindWindowW.Call(uintptr(unsafe.Pointer(pillClassUTF16)), 0); prevLegacy != 0 {
		_, _, _ = pPostMessageW.Call(prevLegacy, wmClose, 0, 0)
		closedPrev = true
	}
	if closedPrev {
		time.Sleep(150 * time.Millisecond)
	}

	hInst, _, _ := pGetModuleHandleW.Call(0)
	cursor, _, _ := pLoadCursorW.Call(0, idcArrow)
	icon, _, _ := pLoadIconW.Call(0, idiApplication)

	policy := DefaultAlertPolicy()
	policy.Threshold = cfg.LowThreshold

	app := &pillApp{
		cfg:            cfg,
		hInst:          hInst,
		trayIcon:       icon,
		pillClassUTF16: pillClassUTF16,
		pillTitleUTF16: pillTitleUTF16,
		tracker:        NewAlertTracker(policy),
		darkMode:       isTaskbarDarkMode(),
		pollReqCh:      make(chan struct{}, 1),
	}
	if msgUTF16, err := syscall.UTF16PtrFromString("TaskbarCreated"); err == nil {
		if id, _, _ := pRegisterWindowMessageW.Call(uintptr(unsafe.Pointer(msgUTF16))); id != 0 {
			app.taskbarCreated = uint32(id)
		}
	}

	hostProc := syscall.NewCallback(func(hwnd, uMsg, wParam, lParam uintptr) uintptr {
		if app.taskbarCreated != 0 && uint32(uMsg) == app.taskbarCreated {
			app.ensureTrayIcon()
			app.destroyPillWindow()
			app.syncTaskbarAndRender(true)
			return 0
		}

		switch uMsg {
		case wmDisplayChange:
			app.syncTaskbarAndRender(true)
			return 0
		case wmTimer:
			if wParam == timerSyncID {
				app.syncTaskbarAndRender(false)
			}
			return 0
		case wmSnapshotReady:
			app.handleSnapshotReady()
			return 0
		case wmTrayCallback:
			switch uint32(lParam & 0xFFFF) {
			case wmRButtonUp:
				app.showContextMenu()
			case wmLButtonUp:
				app.triggerPoll()
			}
			return 0
		case wmCommand:
			switch uint32(wParam & 0xFFFF) {
			case cmdRefreshNow:
				app.triggerPoll()
			case cmdTestToast:
				app.sendToast("Low Battery Test (15%)", "Example alert: Keychron / Razer Naga V2 Pro at 15%.")
			case cmdExitApp:
				_, _, _ = pPostMessageW.Call(hwnd, wmClose, 0, 0)
			}
			return 0
		case wmClose:
			_, _, _ = pKillTimer.Call(hwnd, timerSyncID)
			app.removeTrayIcon()
			app.destroyPillWindow()
			_, _, _ = pDestroyWindow.Call(hwnd)
			return 0
		case wmDestroy:
			_, _, _ = pPostQuitMessage.Call(0)
			return 0
		default:
			ret, _, _ := pDefWindowProcW.Call(hwnd, uMsg, wParam, lParam)
			return ret
		}
	})

	pillProc := syscall.NewCallback(func(hwnd, uMsg, wParam, lParam uintptr) uintptr {
		switch uMsg {
		case wmMouseActivate:
			return maNoActivate
		case wmMouseMove:
			if !app.hover {
				app.hover = true
				tme := trackMouseEventStruct{
					cbSize:    uint32(unsafe.Sizeof(trackMouseEventStruct{})),
					dwFlags:   tmeLeave,
					hwndTrack: hwnd,
				}
				_, _, _ = pTrackMouseEvent.Call(uintptr(unsafe.Pointer(&tme)))
				app.syncTaskbarAndRender(true)
			}
			return 0
		case wmMouseLeave:
			if app.hover {
				app.hover = false
				app.syncTaskbarAndRender(true)
			}
			return 0
		case wmLButtonUp:
			app.triggerPoll()
			return 0
		case wmRButtonUp:
			app.showContextMenu()
			return 0
		case wmDestroy:
			if app.pillHwnd == hwnd {
				app.pillHwnd = 0
				app.parentHwnd = 0
				app.embedded = false
				app.visible = false
				app.hover = false
				app.tooltipHwnd = 0
			}
			return 0
		default:
			ret, _, _ := pDefWindowProcW.Call(hwnd, uMsg, wParam, lParam)
			return ret
		}
	})

	hostWC := wndClassExW{
		cbSize:        uint32(unsafe.Sizeof(wndClassExW{})),
		lpfnWndProc:   hostProc,
		hInstance:     hInst,
		lpszClassName: hostClassUTF16,
	}
	if atom, _, regErr := pRegisterClassExW.Call(uintptr(unsafe.Pointer(&hostWC))); atom == 0 {
		return fmt.Errorf("RegisterClassExW(host) failed: %w", regErr)
	}
	defer func() { _, _, _ = pUnregisterClassW.Call(uintptr(unsafe.Pointer(hostClassUTF16)), hInst) }()

	pillWC := wndClassExW{
		cbSize:        uint32(unsafe.Sizeof(wndClassExW{})),
		lpfnWndProc:   pillProc,
		hInstance:     hInst,
		hCursor:       cursor,
		lpszClassName: pillClassUTF16,
	}
	if atom, _, regErr := pRegisterClassExW.Call(uintptr(unsafe.Pointer(&pillWC))); atom == 0 {
		return fmt.Errorf("RegisterClassExW(pill) failed: %w", regErr)
	}
	defer func() { _, _, _ = pUnregisterClassW.Call(uintptr(unsafe.Pointer(pillClassUTF16)), hInst) }()

	hostHwnd, _, createErr := pCreateWindowExW.Call(
		wsExToolWindow,
		uintptr(unsafe.Pointer(hostClassUTF16)),
		uintptr(unsafe.Pointer(hostTitleUTF16)),
		wsPopup,
		0, 0, 0, 0,
		0, 0, hInst, 0,
	)
	if hostHwnd == 0 {
		return fmt.Errorf("CreateWindowExW(host) failed: %w", createErr)
	}
	app.hostHwnd = hostHwnd
	app.ensureTrayIcon()

	if cfg.TestToast {
		app.sendToast("Low Battery Test (15%)", "Taskbar battery pill is active and 15% toast alerts are working.")
	}

	_, _, _ = pSetTimer.Call(hostHwnd, timerSyncID, timerSyncMillis, 0)
	app.startPoller()
	app.triggerPoll()

	var m msgStruct
	for {
		ret, _, _ := pGetMessageW.Call(uintptr(unsafe.Pointer(&m)), 0, 0, 0)
		if int32(ret) <= 0 {
			break
		}
		_, _, _ = pTranslateMessage.Call(uintptr(unsafe.Pointer(&m)))
		_, _, _ = pDispatchMessageW.Call(uintptr(unsafe.Pointer(&m)))
	}
	return nil
}

func (a *pillApp) startPoller() {
	go func() {
		ticker := time.NewTicker(a.cfg.Interval)
		defer ticker.Stop()
		for {
			select {
			case <-a.pollReqCh:
			case <-ticker.C:
			}
			if a.polling.Swap(true) {
				continue
			}
			snap := PollOnce(8 * time.Second)
			a.mu.Lock()
			a.latest = snap
			a.mu.Unlock()
			a.polling.Store(false)
			if a.hostHwnd != 0 {
				_, _, _ = pPostMessageW.Call(a.hostHwnd, wmSnapshotReady, 0, 0)
			}
		}
	}()
}

func (a *pillApp) triggerPoll() {
	select {
	case a.pollReqCh <- struct{}{}:
	default:
	}
}

func (a *pillApp) handleSnapshotReady() {
	a.mu.Lock()
	snap := a.latest
	a.displayed = snap
	a.mu.Unlock()

	now := time.Now()
	for _, dev := range []DeviceReading{snap.Keyboard, snap.Mouse} {
		if ok, title, body := a.tracker.Evaluate(now, dev); ok {
			a.sendToast(title, body)
		}
	}

	a.updateTooltips(snap)
	a.syncTaskbarAndRender(true)
}

func (a *pillApp) ensurePillWindow(tbHwnd uintptr) bool {
	if a.pillHwnd != 0 {
		alive, _, _ := pIsWindow.Call(a.pillHwnd)
		if alive != 0 {
			if a.embedded {
				curParent, _, _ := pGetParent.Call(a.pillHwnd)
				if curParent == tbHwnd && tbHwnd != 0 {
					return true
				}
			} else if tbHwnd == 0 {
				return true
			}
		}
		a.destroyPillWindow()
	}

	// Prefer embedding directly inside Shell_TrayWnd as a WS_CHILD layered window so it
	// animates, hides, and stacks in lockstep with the Windows 11 taskbar.
	if tbHwnd != 0 {
		hwnd, _, _ := pCreateWindowExW.Call(
			wsExToolWindow|wsExNoActivate|wsExLayered,
			uintptr(unsafe.Pointer(a.pillClassUTF16)),
			uintptr(unsafe.Pointer(a.pillTitleUTF16)),
			wsChild|wsClipSiblings,
			0, 0, 140, 36,
			tbHwnd, 0, a.hInst, 0,
		)
		if hwnd != 0 {
			a.pillHwnd = hwnd
			a.parentHwnd = tbHwnd
			a.embedded = true
			a.visible = false
			a.lastRect = Rect{}
			a.createTooltip()
			a.updateTooltips(a.currentDisplayed())
			return true
		}
	}

	// Fallback standalone topmost popup if Shell_TrayWnd parenting isn't available.
	hwnd, _, _ := pCreateWindowExW.Call(
		wsExTopMost|wsExToolWindow|wsExNoActivate|wsExLayered,
		uintptr(unsafe.Pointer(a.pillClassUTF16)),
		uintptr(unsafe.Pointer(a.pillTitleUTF16)),
		wsPopup,
		0, 0, 140, 36,
		0, 0, a.hInst, 0,
	)
	if hwnd == 0 {
		return false
	}
	a.pillHwnd = hwnd
	a.parentHwnd = 0
	a.embedded = false
	a.visible = false
	a.lastRect = Rect{}
	a.createTooltip()
	a.updateTooltips(a.currentDisplayed())
	return true
}

func (a *pillApp) destroyPillWindow() {
	if a.tooltipHwnd != 0 {
		_, _, _ = pDestroyWindow.Call(a.tooltipHwnd)
		a.tooltipHwnd = 0
	}
	if a.pillHwnd != 0 {
		_, _, _ = pDestroyWindow.Call(a.pillHwnd)
		a.pillHwnd = 0
	}
	a.parentHwnd = 0
	a.embedded = false
	a.visible = false
	a.hover = false
}

func (a *pillApp) currentDisplayed() Snapshot {
	a.mu.Lock()
	defer a.mu.Unlock()
	return a.displayed
}

func (a *pillApp) syncTaskbarAndRender(forceRedraw bool) {
	snap := a.currentDisplayed()
	if !snap.Keyboard.Present && !snap.Mouse.Present {
		a.hidePill()
		return
	}

	tbHwnd, tbRect, trayRect, tbVisible := queryTaskbarRects()
	if tbHwnd == 0 || tbRect.Width() <= 0 {
		a.hidePill()
		return
	}

	if !a.ensurePillWindow(tbHwnd) {
		return
	}

	// In standalone fallback mode, manually hide when taskbar is hidden or a fullscreen app is active.
	if !a.embedded && (!tbVisible || isFullscreenBlocking()) {
		a.hidePill()
		return
	}

	dark := isTaskbarDarkMode()
	themeChanged := dark != a.darkMode
	a.darkMode = dark

	dpi := windowDPI(a.pillHwnd, tbRect)
	dpiChanged := dpi != a.lastDPI
	a.lastDPI = dpi

	items := visibleDevices(snap)
	pillW, pillH := a.measurePillSize(items, tbRect, dpi)
	gap := scalePx(8, dpi)

	var target Rect
	if a.embedded {
		target = ComputeRelativePillRect(tbRect, trayRect, pillW, pillH, gap)
	} else {
		target = ComputePillRect(tbRect, trayRect, pillW, pillH, gap)
	}

	sizeChanged := target.Width() != a.lastRect.Width() || target.Height() != a.lastRect.Height()
	posChanged := target != a.lastRect

	if forceRedraw || themeChanged || dpiChanged || sizeChanged || !a.visible {
		a.renderAndPresent(items, target, dpi)
	} else if posChanged {
		zOrder := uintptr(hwndTop)
		if !a.embedded {
			zOrder = hwndTopMost
		}
		_, _, _ = pSetWindowPos.Call(
			a.pillHwnd,
			zOrder,
			uintptr(target.Left),
			uintptr(target.Top),
			uintptr(target.Width()),
			uintptr(target.Height()),
			swpNoActivate,
		)
	}

	a.lastRect = target
	if !a.visible {
		_, _, _ = pShowWindow.Call(a.pillHwnd, swShowNoActivate)
		a.visible = true
	}

	// Keep pill at top of Shell_TrayWnd's child Z-order (above DesktopWindowContentBridge).
	zOrder := uintptr(hwndTop)
	if !a.embedded {
		zOrder = hwndTopMost
	}
	_, _, _ = pSetWindowPos.Call(
		a.pillHwnd,
		zOrder,
		0, 0, 0, 0,
		swpNoActivate|swpNoSize|swpNoMove,
	)
}

func (a *pillApp) hidePill() {
	if a.visible && a.pillHwnd != 0 {
		_, _, _ = pShowWindow.Call(a.pillHwnd, swHide)
		a.visible = false
	}
}

func (a *pillApp) measurePillSize(items []DeviceReading, tbRect Rect, dpi uint32) (int32, int32) {
	padX := scalePx(11, dpi)
	itemGap := scalePx(14, dpi)
	iconTextGap := scalePx(5, dpi)
	boltGap := scalePx(3, dpi)
	boltW := scalePx(6, dpi)

	hFont := createTaskbarFont(dpi)
	if hFont != 0 {
		defer func() { _, _, _ = pDeleteObject.Call(hFont) }()
	}

	totalW := padX * 2
	for i, item := range items {
		if i > 0 {
			totalW += itemGap
		}
		if item.Key == "keyboard" {
			totalW += scalePx(16, dpi)
		} else {
			totalW += scalePx(9, dpi)
		}
		totalW += iconTextGap
		tw, _ := measureText(hFont, FormatPercent(item))
		totalW += tw
		if item.Charging {
			totalW += boltGap + boltW
		}
	}

	pillH := tbRect.Height() - scalePx(10, dpi)
	minH := scalePx(30, dpi)
	maxH := scalePx(40, dpi)
	if pillH < minH {
		pillH = minH
	}
	if pillH > maxH {
		pillH = maxH
	}
	return totalW, pillH
}

func (a *pillApp) renderAndPresent(items []DeviceReading, target Rect, dpi uint32) {
	w := int(target.Width())
	h := int(target.Height())
	if w < 1 || h < 1 || a.pillHwnd == 0 {
		return
	}

	pal := ThemePalette(a.darkMode)
	fill, border := pal.Fill, pal.Border
	if a.hover {
		fill, border = pal.HoverFill, pal.HoverBorder
	}

	canvas := NewCanvas(w, h)
	radius := float64(scalePx(7, dpi))
	canvas.DrawRoundedPill(radius, fill, border)

	hFont := createTaskbarFont(dpi)
	if hFont != 0 {
		defer func() { _, _, _ = pDeleteObject.Call(hFont) }()
	}

	x := int(scalePx(11, dpi))
	itemGap := int(scalePx(14, dpi))
	iconTextGap := int(scalePx(5, dpi))
	boltGap := int(scalePx(3, dpi))
	boltW := int(scalePx(6, dpi))
	boltH := int(scalePx(11, dpi))
	divHalfH := int(scalePx(4, dpi))

	for i, item := range items {
		if i > 0 {
			divX := x + itemGap/2
			for dy := h/2 - divHalfH; dy <= h/2+divHalfH; dy++ {
				canvas.BlendPixel(divX, dy, pal.Divider, 1.0)
			}
			x += itemGap
		}

		iconCol := IconColor(item, a.darkMode, a.cfg.LowThreshold)
		textCol := AccentColor(item, a.darkMode, a.cfg.LowThreshold)
		if item.Key == "keyboard" {
			kw := int(scalePx(16, dpi))
			kh := int(scalePx(11, dpi))
			canvas.DrawKeyboardIcon(x, (h-kh)/2, kw, kh, iconCol)
			x += kw + iconTextGap
		} else {
			mw := int(scalePx(9, dpi))
			mh := int(scalePx(13, dpi))
			canvas.DrawMouseIcon(x, (h-mh)/2, mw, mh, iconCol)
			x += mw + iconTextGap
		}

		label := FormatPercent(item)
		tw, th, mask := renderTextMask(hFont, label)
		if len(mask) > 0 {
			canvas.CompositeGrayscaleMask(mask, x, (h-th)/2, tw, th, textCol)
		}
		x += tw

		if item.Charging {
			x += boltGap
			canvas.DrawBoltIcon(x, (h-boltH)/2, boltW, boltH, pal.Charging)
			x += boltW
		}
	}

	presentBGRA(a.pillHwnd, target, canvas.Pixels)
}

func presentBGRA(hwnd uintptr, target Rect, pixels []byte) {
	w := int(target.Width())
	h := int(target.Height())
	if w < 1 || h < 1 || len(pixels) < w*h*4 {
		return
	}

	screenDC, _, _ := pGetDC.Call(0)
	if screenDC == 0 {
		return
	}
	defer func() { _, _, _ = pReleaseDC.Call(0, screenDC) }()

	memDC, _, _ := pCreateCompatibleDC.Call(screenDC)
	if memDC == 0 {
		return
	}
	defer func() { _, _, _ = pDeleteDC.Call(memDC) }()

	bmi := bitmapInfoHeader{
		biSize:        uint32(unsafe.Sizeof(bitmapInfoHeader{})),
		biWidth:       int32(w),
		biHeight:      -int32(h), // top-down
		biPlanes:      1,
		biBitCount:    32,
		biCompression: biRGB,
	}

	var bitsPtr unsafe.Pointer
	hBmp, _, _ := pCreateDIBSection.Call(memDC, uintptr(unsafe.Pointer(&bmi)), dibRGBColor, uintptr(unsafe.Pointer(&bitsPtr)), 0, 0)
	if hBmp == 0 || bitsPtr == nil {
		return
	}
	defer func() { _, _, _ = pDeleteObject.Call(hBmp) }()

	dst := unsafe.Slice((*byte)(bitsPtr), w*h*4)
	copy(dst, pixels[:w*h*4])

	oldBmp, _, _ := pSelectObject.Call(memDC, hBmp)
	defer func() { _, _, _ = pSelectObject.Call(memDC, oldBmp) }()

	ptDst := point{x: target.Left, y: target.Top}
	sz := sizeStruct{cx: int32(w), cy: int32(h)}
	ptSrc := point{x: 0, y: 0}
	blend := blendFunction{
		blendOp:             acSrcOver,
		blendFlags:          0,
		sourceConstantAlpha: 255,
		alphaFormat:         acSrcAlpha,
	}

	_, _, _ = pUpdateLayeredWindow.Call(
		hwnd,
		screenDC,
		uintptr(unsafe.Pointer(&ptDst)),
		uintptr(unsafe.Pointer(&sz)),
		memDC,
		uintptr(unsafe.Pointer(&ptSrc)),
		0,
		uintptr(unsafe.Pointer(&blend)),
		ulwAlpha,
	)
}

func renderTextMask(hFont uintptr, text string) (int, int, []byte) {
	if text == "" {
		return 0, 0, nil
	}
	w32, h32 := measureText(hFont, text)
	w := int(w32) + 2
	h := int(h32)
	if w < 1 || h < 1 {
		return 0, 0, nil
	}

	screenDC, _, _ := pGetDC.Call(0)
	if screenDC == 0 {
		return 0, 0, nil
	}
	defer func() { _, _, _ = pReleaseDC.Call(0, screenDC) }()

	memDC, _, _ := pCreateCompatibleDC.Call(screenDC)
	if memDC == 0 {
		return 0, 0, nil
	}
	defer func() { _, _, _ = pDeleteDC.Call(memDC) }()

	bmi := bitmapInfoHeader{
		biSize:        uint32(unsafe.Sizeof(bitmapInfoHeader{})),
		biWidth:       int32(w),
		biHeight:      -int32(h),
		biPlanes:      1,
		biBitCount:    32,
		biCompression: biRGB,
	}
	var bitsPtr unsafe.Pointer
	hBmp, _, _ := pCreateDIBSection.Call(memDC, uintptr(unsafe.Pointer(&bmi)), dibRGBColor, uintptr(unsafe.Pointer(&bitsPtr)), 0, 0)
	if hBmp == 0 || bitsPtr == nil {
		return 0, 0, nil
	}
	defer func() { _, _, _ = pDeleteObject.Call(hBmp) }()

	oldBmp, _, _ := pSelectObject.Call(memDC, hBmp)
	defer func() { _, _, _ = pSelectObject.Call(memDC, oldBmp) }()

	var oldFont uintptr
	if hFont != 0 {
		oldFont, _, _ = pSelectObject.Call(memDC, hFont)
		defer func() { _, _, _ = pSelectObject.Call(memDC, oldFont) }()
	}

	u16, err := syscall.UTF16FromString(text)
	if err != nil || len(u16) <= 1 {
		return 0, 0, nil
	}

	_, _, _ = pSetBkMode.Call(memDC, transparentBk)
	_, _, _ = pSetTextColor.Call(memDC, 0x00FFFFFF)
	rc := winRect{left: 0, top: 0, right: int32(w), bottom: int32(h)}
	_, _, _ = pDrawTextW.Call(
		memDC,
		uintptr(unsafe.Pointer(&u16[0])),
		uintptr(len(u16)-1),
		uintptr(unsafe.Pointer(&rc)),
		dtSingleLine|dtNoPrefix,
	)
	_, _, _ = pGdiFlush.Call()

	src := unsafe.Slice((*byte)(bitsPtr), w*h*4)
	out := make([]byte, len(src))
	copy(out, src)
	return w, h, out
}

func measureText(hFont uintptr, text string) (int32, int32) {
	if text == "" {
		return 0, 0
	}
	u16, err := syscall.UTF16FromString(text)
	if err != nil || len(u16) <= 1 {
		return 0, 0
	}
	dc, _, _ := pGetDC.Call(0)
	if dc == 0 {
		return 36, 16
	}
	defer func() { _, _, _ = pReleaseDC.Call(0, dc) }()

	var oldFont uintptr
	if hFont != 0 {
		oldFont, _, _ = pSelectObject.Call(dc, hFont)
		defer func() { _, _, _ = pSelectObject.Call(dc, oldFont) }()
	}
	var rc winRect
	_, _, _ = pDrawTextW.Call(
		dc,
		uintptr(unsafe.Pointer(&u16[0])),
		uintptr(len(u16)-1),
		uintptr(unsafe.Pointer(&rc)),
		dtCalcrect|dtSingleLine|dtNoPrefix,
	)
	return rc.right - rc.left, rc.bottom - rc.top
}

func createTaskbarFont(dpi uint32) uintptr {
	fontFace, err := syscall.UTF16PtrFromString("Segoe UI")
	if err != nil {
		return 0
	}
	// 10pt Regular matches native Windows 11 taskbar clock/weather typography.
	height, _, _ := pMulDiv.Call(10, uintptr(dpi), 72)
	negH := uintptr(-int32(height))
	hFont, _, _ := pCreateFontW.Call(
		negH,
		0, 0, 0,
		fwNormal,
		0, 0, 0,
		1, // DEFAULT_CHARSET
		0, 0,
		antialiasedQual,
		0,
		uintptr(unsafe.Pointer(fontFace)),
	)
	return hFont
}

func (a *pillApp) createTooltip() {
	if a.pillHwnd == 0 {
		return
	}
	ttClass, err := syscall.UTF16PtrFromString("tooltips_class32")
	if err != nil {
		return
	}
	tt, _, _ := pCreateWindowExW.Call(
		wsExTopMost,
		uintptr(unsafe.Pointer(ttClass)),
		0,
		wsPopup|ttsAlwaysTip|ttsNoPrefix,
		0, 0, 0, 0,
		a.pillHwnd, 0, a.hInst, 0,
	)
	if tt == 0 {
		return
	}
	a.tooltipHwnd = tt
	_, _, _ = pSendMessageW.Call(tt, ttmSetMaxWidth, 0, 360)

	initText, _ := syscall.UTF16PtrFromString("Peripheral Battery Status")
	ti := toolInfoW{
		cbSize:   uint32(unsafe.Sizeof(toolInfoW{})),
		uFlags:   ttfIdIsHwnd | ttfSubclass,
		hwnd:     a.pillHwnd,
		uId:      a.pillHwnd,
		hinst:    a.hInst,
		lpszText: initText,
	}
	_, _, _ = pSendMessageW.Call(tt, ttmAddToolW, 0, uintptr(unsafe.Pointer(&ti)))
}

func (a *pillApp) updateTooltips(snap Snapshot) {
	tip := formatTooltip(snap)
	if a.tooltipHwnd != 0 && a.pillHwnd != 0 {
		if tipPtr, err := syscall.UTF16PtrFromString(tip); err == nil {
			ti := toolInfoW{
				cbSize:   uint32(unsafe.Sizeof(toolInfoW{})),
				uFlags:   ttfIdIsHwnd | ttfSubclass,
				hwnd:     a.pillHwnd,
				uId:      a.pillHwnd,
				hinst:    a.hInst,
				lpszText: tipPtr,
			}
			_, _, _ = pSendMessageW.Call(a.tooltipHwnd, ttmUpdateTipW, 0, uintptr(unsafe.Pointer(&ti)))
		}
	}

	if a.trayAdded && a.hostHwnd != 0 {
		var nid notifyIconDataW
		nid.cbSize = uint32(unsafe.Sizeof(nid))
		nid.hWnd = a.hostHwnd
		nid.uID = 1
		nid.uFlags = nifTip
		copyUTF16Bounded(nid.szTip[:], strings.ReplaceAll(tip, "\n", " | "))
		_, _, _ = pShellNotifyIconW.Call(nimModify, uintptr(unsafe.Pointer(&nid)))
	}
}

func (a *pillApp) ensureTrayIcon() {
	if a.hostHwnd == 0 {
		return
	}
	var nid notifyIconDataW
	nid.cbSize = uint32(unsafe.Sizeof(nid))
	nid.hWnd = a.hostHwnd
	nid.uID = 1
	nid.uFlags = nifMessage | nifIcon | nifTip
	nid.uCallbackMessage = wmTrayCallback
	nid.hIcon = a.trayIcon
	copyUTF16Bounded(nid.szTip[:], "Peripheral Battery Pill")

	ok, _, _ := pShellNotifyIconW.Call(nimAdd, uintptr(unsafe.Pointer(&nid)))
	if ok != 0 {
		a.trayAdded = true
		nid.uTimeoutOrVer = notifyVer4
		_, _, _ = pShellNotifyIconW.Call(nimSetVersion, uintptr(unsafe.Pointer(&nid)))
	}
}

func (a *pillApp) removeTrayIcon() {
	if !a.trayAdded || a.hostHwnd == 0 {
		return
	}
	var nid notifyIconDataW
	nid.cbSize = uint32(unsafe.Sizeof(nid))
	nid.hWnd = a.hostHwnd
	nid.uID = 1
	_, _, _ = pShellNotifyIconW.Call(nimDelete, uintptr(unsafe.Pointer(&nid)))
	a.trayAdded = false
}

func (a *pillApp) sendToast(title, body string) {
	if a.hostHwnd == 0 {
		return
	}
	if !a.trayAdded {
		a.ensureTrayIcon()
	}
	var nid notifyIconDataW
	nid.cbSize = uint32(unsafe.Sizeof(nid))
	nid.hWnd = a.hostHwnd
	nid.uID = 1
	nid.uFlags = nifInfo
	nid.dwInfoFlags = niifWarning
	copyUTF16Bounded(nid.szInfoTitle[:], title)
	copyUTF16Bounded(nid.szInfo[:], body)
	_, _, _ = pShellNotifyIconW.Call(nimModify, uintptr(unsafe.Pointer(&nid)))
}

func (a *pillApp) showContextMenu() {
	if a.hostHwnd == 0 {
		return
	}
	menu, _, _ := pCreatePopupMenu.Call()
	if menu == 0 {
		return
	}
	defer func() { _, _, _ = pDestroyMenu.Call(menu) }()

	appendMenuItem(menu, cmdRefreshNow, "Refresh now")
	appendMenuItem(menu, cmdTestToast, "Test 15% toast")
	appendMenuItem(menu, cmdExitApp, "Exit")

	var pt point
	_, _, _ = pGetCursorPos.Call(uintptr(unsafe.Pointer(&pt)))
	_, _, _ = pSetForegroundWindow.Call(a.hostHwnd)
	_, _, _ = pTrackPopupMenu.Call(menu, tpmRightBtn, uintptr(pt.x), uintptr(pt.y), 0, a.hostHwnd, 0)
	_, _, _ = pPostMessageW.Call(a.hostHwnd, 0, 0, 0)
}

func appendMenuItem(menu uintptr, id uint32, label string) {
	u16, err := syscall.UTF16PtrFromString(label)
	if err != nil {
		return
	}
	_, _, _ = pAppendMenuW.Call(menu, mfString, uintptr(id), uintptr(unsafe.Pointer(u16)))
}

func visibleDevices(snap Snapshot) []DeviceReading {
	out := make([]DeviceReading, 0, 2)
	if snap.Keyboard.Present {
		out = append(out, snap.Keyboard)
	}
	if snap.Mouse.Present {
		out = append(out, snap.Mouse)
	}
	return out
}

func formatTooltip(snap Snapshot) string {
	lines := make([]string, 0, 2)
	for _, dev := range visibleDevices(snap) {
		detail := strings.TrimSpace(dev.Detail)
		if detail == "" {
			detail = FormatPercent(dev)
		}
		lines = append(lines, fmt.Sprintf("%s: %s", dev.Name, detail))
	}
	if len(lines) == 0 {
		return "No wireless keyboard/mouse detected"
	}
	return strings.Join(lines, "\n") + "\nLeft-click: refresh · Right-click: menu"
}

func queryTaskbarRects() (uintptr, Rect, Rect, bool) {
	tbClass, err := syscall.UTF16PtrFromString("Shell_TrayWnd")
	if err != nil {
		return 0, Rect{}, Rect{}, false
	}
	tbHwnd, _, _ := pFindWindowW.Call(uintptr(unsafe.Pointer(tbClass)), 0)
	if tbHwnd == 0 {
		return 0, Rect{}, Rect{}, false
	}
	vis, _, _ := pIsWindowVisible.Call(tbHwnd)

	var tbW winRect
	ok, _, _ := pGetWindowRect.Call(tbHwnd, uintptr(unsafe.Pointer(&tbW)))
	if ok == 0 {
		return tbHwnd, Rect{}, Rect{}, vis != 0
	}
	tbRect := Rect{Left: tbW.left, Top: tbW.top, Right: tbW.right, Bottom: tbW.bottom}

	var trayRect Rect
	if tnClass, err := syscall.UTF16PtrFromString("TrayNotifyWnd"); err == nil {
		tnHwnd, _, _ := pFindWindowExW.Call(tbHwnd, 0, uintptr(unsafe.Pointer(tnClass)), 0)
		if tnHwnd != 0 {
			var tnW winRect
			if okTN, _, _ := pGetWindowRect.Call(tnHwnd, uintptr(unsafe.Pointer(&tnW))); okTN != 0 {
				trayRect = Rect{Left: tnW.left, Top: tnW.top, Right: tnW.right, Bottom: tnW.bottom}
			}
		}
	}
	return tbHwnd, tbRect, trayRect, vis != 0
}

func isFullscreenBlocking() bool {
	var state uint32
	hr, _, _ := pSHQueryUserNotificationState.Call(uintptr(unsafe.Pointer(&state)))
	if hr != 0 {
		return false
	}
	return state == qunsBusy || state == qunsD3DFullscreen || state == qunsPresentation
}

func windowDPI(hwnd uintptr, tbRect Rect) uint32 {
	if pGetDpiForWindow.Find() == nil && hwnd != 0 {
		if d, _, _ := pGetDpiForWindow.Call(hwnd); d > 0 {
			return uint32(d)
		}
	}
	if dc, _, _ := pGetDC.Call(0); dc != 0 {
		defer func() { _, _, _ = pReleaseDC.Call(0, dc) }()
		if d, _, _ := pGetDeviceCaps.Call(dc, logPixelSY); d > 0 {
			return uint32(d)
		}
	}
	if tbRect.Height() >= 60 {
		return 120
	}
	return 96
}

func scalePx(px int32, dpi uint32) int32 {
	if dpi <= 0 {
		dpi = 96
	}
	v := int32((int64(px)*int64(dpi) + 48) / 96)
	if v < 1 {
		v = 1
	}
	return v
}

func isTaskbarDarkMode() bool {
	subKey, err := syscall.UTF16PtrFromString(`Software\Microsoft\Windows\CurrentVersion\Themes\Personalize`)
	if err != nil {
		return true
	}
	var hKey uintptr
	rc, _, _ := pRegOpenKeyExW.Call(hkeyCurrentUser, uintptr(unsafe.Pointer(subKey)), 0, keyRead, uintptr(unsafe.Pointer(&hKey)))
	if rc != 0 || hKey == 0 {
		return true
	}
	defer func() { _, _, _ = pRegCloseKey.Call(hKey) }()

	valName, err := syscall.UTF16PtrFromString("SystemUsesLightTheme")
	if err != nil {
		return true
	}
	var typ uint32
	var val uint32
	size := uint32(unsafe.Sizeof(val))
	rc, _, _ = pRegQueryValueExW.Call(hKey, uintptr(unsafe.Pointer(valName)), 0, uintptr(unsafe.Pointer(&typ)), uintptr(unsafe.Pointer(&val)), uintptr(unsafe.Pointer(&size)))
	if rc != 0 || typ != regDword {
		return true
	}
	return val == 0
}

func copyUTF16Bounded(dst []uint16, s string) {
	if len(dst) == 0 {
		return
	}
	for i := range dst {
		dst[i] = 0
	}
	u16, err := syscall.UTF16FromString(s)
	if err != nil {
		return
	}
	maxCopy := len(dst) - 1
	if len(u16)-1 < maxCopy {
		maxCopy = len(u16) - 1
	}
	if maxCopy > 0 {
		copy(dst[:maxCopy], u16[:maxCopy])
	}
}
