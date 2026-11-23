//go:build windows

package winhid

import (
	"encoding/binary"
	"errors"
	"fmt"
	"runtime"
	"strings"
	"syscall"
	"time"
	"unsafe"
)

const (
	digcfPresent         = 0x00000002
	digcfDeviceInterface = 0x00000010

	fileShareRead      = 0x00000001
	fileShareWrite     = 0x00000002
	openExisting       = 3
	fileFlagOverlapped = 0x40000000

	hidpStatusSuccess = 0x00110000

	waitObject0  = 0x00000000
	waitTimeout  = 0x00000102
	waitFailed   = 0xFFFFFFFF
	errOpAborted = syscall.Errno(995) // ERROR_OPERATION_ABORTED
)

var (
	hidDLL      = syscall.NewLazyDLL("hid.dll")
	setupapiDLL = syscall.NewLazyDLL("setupapi.dll")
	kernel32DLL = syscall.NewLazyDLL("kernel32.dll")

	procHidDGetHidGuid       = hidDLL.NewProc("HidD_GetHidGuid")
	procHidDGetAttributes    = hidDLL.NewProc("HidD_GetAttributes")
	procHidDGetPreparsedData = hidDLL.NewProc("HidD_GetPreparsedData")
	procHidDFreePreparsed    = hidDLL.NewProc("HidD_FreePreparsedData")
	procHidPGetCaps          = hidDLL.NewProc("HidP_GetCaps")
	procHidDSetFeature       = hidDLL.NewProc("HidD_SetFeature")
	procHidDGetFeature       = hidDLL.NewProc("HidD_GetFeature")
	procHidDFlushQueue       = hidDLL.NewProc("HidD_FlushQueue")

	procSetupDiGetClassDevsW             = setupapiDLL.NewProc("SetupDiGetClassDevsW")
	procSetupDiEnumDeviceInterfaces      = setupapiDLL.NewProc("SetupDiEnumDeviceInterfaces")
	procSetupDiGetDeviceInterfaceDetailW = setupapiDLL.NewProc("SetupDiGetDeviceInterfaceDetailW")
	procSetupDiDestroyDeviceInfoList     = setupapiDLL.NewProc("SetupDiDestroyDeviceInfoList")

	procCreateFileW         = kernel32DLL.NewProc("CreateFileW")
	procCloseHandle         = kernel32DLL.NewProc("CloseHandle")
	procReadFile            = kernel32DLL.NewProc("ReadFile")
	procWriteFile           = kernel32DLL.NewProc("WriteFile")
	procCreateEventW        = kernel32DLL.NewProc("CreateEventW")
	procWaitForSingleObject = kernel32DLL.NewProc("WaitForSingleObject")
	procGetOverlappedResult = kernel32DLL.NewProc("GetOverlappedResult")
	procCancelIoEx          = kernel32DLL.NewProc("CancelIoEx")
)

type guid [16]byte

type spDeviceInterfaceData struct {
	cbSize             uint32
	interfaceClassGUID guid
	flags              uint32
	reserved           uintptr
}

type hiddAttributes struct {
	size          uint32
	vendorID      uint16
	productID     uint16
	versionNumber uint16
}

type hidpCaps struct {
	usage                     uint16
	usagePage                 uint16
	inputReportByteLength     uint16
	outputReportByteLength    uint16
	featureReportByteLength   uint16
	reserved                  [17]uint16
	numberLinkCollectionNodes uint16
	numberInputButtonCaps     uint16
	numberInputValueCaps      uint16
	numberInputDataIndices    uint16
	numberOutputButtonCaps    uint16
	numberOutputValueCaps     uint16
	numberOutputDataIndices   uint16
	numberFeatureButtonCaps   uint16
	numberFeatureValueCaps    uint16
	numberFeatureDataIndices  uint16
}

// EnumerateByVID lists all currently present Windows HID interfaces matching vid.
func EnumerateByVID(vid uint16) ([]DeviceInfo, error) {
	var hidGUID guid
	_, _, _ = procHidDGetHidGuid.Call(uintptr(unsafe.Pointer(&hidGUID)))

	devInfo, _, err := procSetupDiGetClassDevsW.Call(
		uintptr(unsafe.Pointer(&hidGUID)),
		0,
		0,
		digcfPresent|digcfDeviceInterface,
	)
	if devInfo == uintptr(InvalidHandle) {
		return nil, fmt.Errorf("SetupDiGetClassDevsW failed: %w", err)
	}
	defer func() {
		_, _, _ = procSetupDiDestroyDeviceInfoList.Call(devInfo)
	}()

	vidFilter := fmt.Sprintf("vid_%04x", vid)
	var results []DeviceInfo

	for idx := uint32(0); ; idx++ {
		ifData := spDeviceInterfaceData{
			cbSize: uint32(unsafe.Sizeof(spDeviceInterfaceData{})),
		}
		ok, _, _ := procSetupDiEnumDeviceInterfaces.Call(
			devInfo,
			0,
			uintptr(unsafe.Pointer(&hidGUID)),
			uintptr(idx),
			uintptr(unsafe.Pointer(&ifData)),
		)
		if ok == 0 {
			break
		}

		var requiredSize uint32
		_, _, _ = procSetupDiGetDeviceInterfaceDetailW.Call(
			devInfo,
			uintptr(unsafe.Pointer(&ifData)),
			0,
			0,
			uintptr(unsafe.Pointer(&requiredSize)),
			0,
		)
		if requiredSize < 8 {
			continue
		}

		detailBuf := make([]byte, requiredSize)
		cbDetail := uint32(6)
		if unsafe.Sizeof(uintptr(0)) == 8 {
			cbDetail = 8
		}
		binary.LittleEndian.PutUint32(detailBuf[0:4], cbDetail)

		okDetail, _, _ := procSetupDiGetDeviceInterfaceDetailW.Call(
			devInfo,
			uintptr(unsafe.Pointer(&ifData)),
			uintptr(unsafe.Pointer(&detailBuf[0])),
			uintptr(requiredSize),
			uintptr(unsafe.Pointer(&requiredSize)),
			0,
		)
		if okDetail == 0 {
			continue
		}

		path := utf16BytesToString(detailBuf[4:])
		if !strings.Contains(strings.ToLower(path), vidFilter) {
			continue
		}

		if info, okInspect := inspectHID(path); okInspect {
			results = append(results, info)
		}
	}

	return results, nil
}

// Open opens a Windows HID interface path with the requested access and overlapped flag.
func Open(path string, access uint32, overlapped bool) (Handle, error) {
	pathUTF16, err := syscall.UTF16PtrFromString(path)
	if err != nil {
		return InvalidHandle, err
	}

	var flags uint32
	if overlapped {
		flags = fileFlagOverlapped
	}

	h, _, callErr := procCreateFileW.Call(
		uintptr(unsafe.Pointer(pathUTF16)),
		uintptr(access),
		fileShareRead|fileShareWrite,
		0,
		openExisting,
		uintptr(flags),
		0,
	)
	if h == uintptr(InvalidHandle) {
		return InvalidHandle, fmt.Errorf("CreateFileW(%s) failed: %w", path, callErr)
	}
	return Handle(h), nil
}

// Close closes an open Win32 HID handle.
func Close(h Handle) {
	if h != 0 && h != InvalidHandle {
		_, _, _ = procCloseHandle.Call(uintptr(h))
	}
}

// SetFeature sends an HID feature report via HidD_SetFeature.
func SetFeature(h Handle, report []byte) error {
	if len(report) == 0 {
		return errors.New("SetFeature: empty report")
	}
	ok, _, callErr := procHidDSetFeature.Call(
		uintptr(h),
		uintptr(unsafe.Pointer(&report[0])),
		uintptr(len(report)),
	)
	runtime.KeepAlive(report)
	if ok == 0 {
		return fmt.Errorf("HidD_SetFeature failed: %w", callErr)
	}
	return nil
}

// GetFeature reads an HID feature report via HidD_GetFeature.
func GetFeature(h Handle, report []byte) error {
	if len(report) == 0 {
		return errors.New("GetFeature: empty report")
	}
	ok, _, callErr := procHidDGetFeature.Call(
		uintptr(h),
		uintptr(unsafe.Pointer(&report[0])),
		uintptr(len(report)),
	)
	runtime.KeepAlive(report)
	if ok == 0 {
		return fmt.Errorf("HidD_GetFeature failed: %w", callErr)
	}
	return nil
}

// FlushInput clears queued input reports from the HID driver ring buffer.
func FlushInput(h Handle) error {
	ok, _, callErr := procHidDFlushQueue.Call(uintptr(h))
	if ok == 0 {
		return fmt.Errorf("HidD_FlushQueue failed: %w", callErr)
	}
	return nil
}

// WriteReport writes an HID output report using overlapped I/O bounded by timeout.
func WriteReport(h Handle, report []byte, timeout time.Duration) error {
	if len(report) == 0 {
		return errors.New("WriteReport: empty report")
	}
	_, err := doOverlappedIO(h, report, timeout, true)
	return err
}

// ReadReport reads an HID input report using overlapped I/O bounded by timeout.
func ReadReport(h Handle, buf []byte, timeout time.Duration) (int, error) {
	if len(buf) == 0 {
		return 0, errors.New("ReadReport: empty buffer")
	}
	return doOverlappedIO(h, buf, timeout, false)
}

func doOverlappedIO(h Handle, buf []byte, timeout time.Duration, isWrite bool) (int, error) {
	ev, _, evErr := procCreateEventW.Call(0, 1, 0, 0)
	if ev == 0 {
		return 0, fmt.Errorf("CreateEventW failed: %w", evErr)
	}
	defer func() {
		_, _, _ = procCloseHandle.Call(ev)
	}()

	var ov syscall.Overlapped
	ov.HEvent = syscall.Handle(ev)

	var transferred uint32
	proc := procReadFile
	opName := "ReadFile"
	if isWrite {
		proc = procWriteFile
		opName = "WriteFile"
	}

	ok, _, callErr := proc.Call(
		uintptr(h),
		uintptr(unsafe.Pointer(&buf[0])),
		uintptr(len(buf)),
		uintptr(unsafe.Pointer(&transferred)),
		uintptr(unsafe.Pointer(&ov)),
	)
	runtime.KeepAlive(buf)
	runtime.KeepAlive(&ov)

	if ok != 0 {
		return int(transferred), nil
	}
	if !errors.Is(callErr, syscall.ERROR_IO_PENDING) {
		return 0, fmt.Errorf("%s failed: %w", opName, callErr)
	}

	waitMS := timeoutToMillis(timeout)
	waitRes, _, waitErr := procWaitForSingleObject.Call(ev, uintptr(waitMS))
	switch waitRes {
	case waitObject0:
		okRes, _, resErr := procGetOverlappedResult.Call(
			uintptr(h),
			uintptr(unsafe.Pointer(&ov)),
			uintptr(unsafe.Pointer(&transferred)),
			0,
		)
		runtime.KeepAlive(buf)
		runtime.KeepAlive(&ov)
		if okRes == 0 {
			return 0, fmt.Errorf("%s GetOverlappedResult failed: %w", opName, resErr)
		}
		return int(transferred), nil

	case waitTimeout:
		// Cancel pending IRP and wait synchronously for kernel teardown before
		// returning so the kernel never writes to freed stack/heap buffers.
		_, _, _ = procCancelIoEx.Call(uintptr(h), uintptr(unsafe.Pointer(&ov)))
		okRes, _, resErr := procGetOverlappedResult.Call(
			uintptr(h),
			uintptr(unsafe.Pointer(&ov)),
			uintptr(unsafe.Pointer(&transferred)),
			1, // bWait = TRUE
		)
		runtime.KeepAlive(buf)
		runtime.KeepAlive(&ov)
		if okRes != 0 {
			return int(transferred), nil
		}
		if errors.Is(resErr, errOpAborted) {
			return 0, ErrTimeout
		}
		return 0, fmt.Errorf("%s cancelled with error: %w", opName, resErr)

	case waitFailed:
		_, _, _ = procCancelIoEx.Call(uintptr(h), uintptr(unsafe.Pointer(&ov)))
		_, _, _ = procGetOverlappedResult.Call(
			uintptr(h),
			uintptr(unsafe.Pointer(&ov)),
			uintptr(unsafe.Pointer(&transferred)),
			1,
		)
		runtime.KeepAlive(buf)
		runtime.KeepAlive(&ov)
		return 0, fmt.Errorf("%s WaitForSingleObject failed: %w", opName, waitErr)

	default:
		_, _, _ = procCancelIoEx.Call(uintptr(h), uintptr(unsafe.Pointer(&ov)))
		_, _, _ = procGetOverlappedResult.Call(
			uintptr(h),
			uintptr(unsafe.Pointer(&ov)),
			uintptr(unsafe.Pointer(&transferred)),
			1,
		)
		runtime.KeepAlive(buf)
		runtime.KeepAlive(&ov)
		return 0, fmt.Errorf("%s unexpected wait status 0x%X", opName, waitRes)
	}
}

func timeoutToMillis(timeout time.Duration) uint32 {
	if timeout <= 0 {
		return 0
	}
	ms := timeout.Milliseconds()
	if ms < 1 {
		return 1
	}
	if ms > 0xFFFFFFFE {
		return 0xFFFFFFFE
	}
	return uint32(ms)
}

func inspectHID(path string) (DeviceInfo, bool) {
	h, err := Open(path, AccessNone, false)
	if err != nil {
		return DeviceInfo{}, false
	}
	defer Close(h)

	attr := hiddAttributes{
		size: uint32(unsafe.Sizeof(hiddAttributes{})),
	}
	okAttr, _, _ := procHidDGetAttributes.Call(uintptr(h), uintptr(unsafe.Pointer(&attr)))
	if okAttr == 0 {
		return DeviceInfo{}, false
	}

	info := DeviceInfo{
		Path:          path,
		VID:           attr.vendorID,
		PID:           attr.productID,
		VersionNumber: attr.versionNumber,
	}

	var preparsed uintptr
	okPre, _, _ := procHidDGetPreparsedData.Call(uintptr(h), uintptr(unsafe.Pointer(&preparsed)))
	if okPre != 0 && preparsed != 0 {
		var caps hidpCaps
		status, _, _ := procHidPGetCaps.Call(preparsed, uintptr(unsafe.Pointer(&caps)))
		if status == hidpStatusSuccess {
			info.UsagePage = caps.usagePage
			info.Usage = caps.usage
			info.InputReportLength = caps.inputReportByteLength
			info.OutputReportLength = caps.outputReportByteLength
			info.FeatureReportLength = caps.featureReportByteLength
		}
		_, _, _ = procHidDFreePreparsed.Call(preparsed)
	}

	return info, true
}

func utf16BytesToString(b []byte) string {
	n := len(b) / 2
	if n == 0 {
		return ""
	}
	u := make([]uint16, 0, n)
	for i := 0; i+1 < len(b); i += 2 {
		v := binary.LittleEndian.Uint16(b[i : i+2])
		if v == 0 {
			break
		}
		u = append(u, v)
	}
	return syscall.UTF16ToString(u)
}
