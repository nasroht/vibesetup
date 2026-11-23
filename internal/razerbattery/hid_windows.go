//go:build windows

package razerbattery

import (
	"encoding/binary"
	"fmt"
	"strings"
	"syscall"
	"time"
	"unsafe"
)

const (
	digcfPresent         = 0x00000002
	digcfDeviceInterface = 0x00000010

	fileShareRead  = 0x00000001
	fileShareWrite = 0x00000002
	openExisting   = 3

	hidpStatusSuccess = 0x00110000
	invalidHandle     = ^uintptr(0)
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

	procSetupDiGetClassDevsW             = setupapiDLL.NewProc("SetupDiGetClassDevsW")
	procSetupDiEnumDeviceInterfaces      = setupapiDLL.NewProc("SetupDiEnumDeviceInterfaces")
	procSetupDiGetDeviceInterfaceDetailW = setupapiDLL.NewProc("SetupDiGetDeviceInterfaceDetailW")
	procSetupDiDestroyDeviceInfoList     = setupapiDLL.NewProc("SetupDiDestroyDeviceInfoList")

	procCreateFileW = kernel32DLL.NewProc("CreateFileW")
	procCloseHandle = kernel32DLL.NewProc("CloseHandle")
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

type windowsHIDTransport struct{}

// NewPlatformTransport returns a pure-Go Win32 HID transport using hid.dll and setupapi.dll.
func NewPlatformTransport() (Transport, error) {
	return &windowsHIDTransport{}, nil
}

func (t *windowsHIDTransport) EnumerateRazer() ([]HIDDevice, error) {
	var hidGUID guid
	_, _, _ = procHidDGetHidGuid.Call(uintptr(unsafe.Pointer(&hidGUID)))

	devInfo, _, err := procSetupDiGetClassDevsW.Call(
		uintptr(unsafe.Pointer(&hidGUID)),
		0,
		0,
		digcfPresent|digcfDeviceInterface,
	)
	if devInfo == invalidHandle {
		return nil, fmt.Errorf("SetupDiGetClassDevsW failed: %w", err)
	}
	defer func() {
		_, _, _ = procSetupDiDestroyDeviceInfoList.Call(devInfo)
	}()

	var results []HIDDevice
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
		if !strings.Contains(strings.ToLower(path), "vid_1532") {
			continue
		}

		dev, okRead := inspectRazerHID(path)
		if okRead {
			results = append(results, dev)
		}
	}

	return results, nil
}

func (t *windowsHIDTransport) Exchange(path string, req [WindowsReportLength]byte, wait time.Duration) ([WindowsReportLength]byte, error) {
	var resp [WindowsReportLength]byte

	handle, err := openHIDPath(path)
	if err != nil {
		return resp, err
	}
	defer func() {
		_, _, _ = procCloseHandle.Call(handle)
	}()

	okSet, _, callErr := procHidDSetFeature.Call(
		handle,
		uintptr(unsafe.Pointer(&req[0])),
		uintptr(len(req)),
	)
	if okSet == 0 {
		return resp, fmt.Errorf("HidD_SetFeature failed: %w", callErr)
	}

	if wait > 0 {
		time.Sleep(wait)
	}

	resp[0] = 0x00
	okGet, _, callErr := procHidDGetFeature.Call(
		handle,
		uintptr(unsafe.Pointer(&resp[0])),
		uintptr(len(resp)),
	)
	if okGet == 0 {
		return resp, fmt.Errorf("HidD_GetFeature failed: %w", callErr)
	}

	return resp, nil
}

func inspectRazerHID(path string) (HIDDevice, bool) {
	handle, err := openHIDPath(path)
	if err != nil {
		return HIDDevice{}, false
	}
	defer func() {
		_, _, _ = procCloseHandle.Call(handle)
	}()

	attr := hiddAttributes{
		size: uint32(unsafe.Sizeof(hiddAttributes{})),
	}
	okAttr, _, _ := procHidDGetAttributes.Call(handle, uintptr(unsafe.Pointer(&attr)))
	if okAttr == 0 {
		return HIDDevice{}, false
	}

	var featLen uint16
	var preparsed uintptr
	okPre, _, _ := procHidDGetPreparsedData.Call(handle, uintptr(unsafe.Pointer(&preparsed)))
	if okPre != 0 && preparsed != 0 {
		var caps hidpCaps
		status, _, _ := procHidPGetCaps.Call(preparsed, uintptr(unsafe.Pointer(&caps)))
		if status == hidpStatusSuccess {
			featLen = caps.featureReportByteLength
		}
		_, _, _ = procHidDFreePreparsed.Call(preparsed)
	}

	return HIDDevice{
		Path:                path,
		VID:                 attr.vendorID,
		PID:                 attr.productID,
		FeatureReportLength: featLen,
	}, true
}

func openHIDPath(path string) (uintptr, error) {
	pathUTF16, err := syscall.UTF16PtrFromString(path)
	if err != nil {
		return invalidHandle, err
	}
	handle, _, callErr := procCreateFileW.Call(
		uintptr(unsafe.Pointer(pathUTF16)),
		0, // dwDesiredAccess=0 permits HidD_SetFeature/GetFeature without exclusive mouse access
		fileShareRead|fileShareWrite,
		0,
		openExisting,
		0,
		0,
	)
	if handle == invalidHandle {
		return invalidHandle, fmt.Errorf("CreateFileW(%s) failed: %w", path, callErr)
	}
	return handle, nil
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
