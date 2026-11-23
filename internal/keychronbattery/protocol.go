package keychronbattery

import (
	"encoding/binary"
	"errors"
	"fmt"
)

const (
	// KeychronVendorID is the USB Vendor ID for Keychron keyboards and receivers.
	KeychronVendorID uint16 = 0x3434

	// Supported Keychron K2 HE wired PIDs and Keychron Link 2.4 GHz dongle PID.
	PIDK2HEANSI     uint16 = 0x0E20
	PIDK2HEISO      uint16 = 0x0E21
	PIDK2HEJIS      uint16 = 0x0E22
	PIDKeychronLink uint16 = 0xD030

	// RawHIDUsagePage and RawHIDUsage identify Keychron's QMK Raw HID interface.
	RawHIDUsagePage uint16 = 0xFF60
	RawHIDUsage     uint16 = 0x0061

	// QMK raw HID payload is 32 bytes; Windows prepends a 1-byte Report ID (0x00).
	ReportLength        = 32
	WindowsReportLength = 33

	// Custom KC_GET_BATTERY opcode (0xA4) and stock unsupported sentinel (0xFF).
	CmdGetBattery  byte = 0xA4
	CmdUnsupported byte = 0xFF
)

var (
	// ErrUnsupportedFirmware indicates the keyboard answered 0xFF (stock firmware without 0xA4).
	ErrUnsupportedFirmware = errors.New("keyboard firmware does not support KC_GET_BATTERY (0xA4)")
	// ErrNotBatteryReport indicates a non-battery raw HID frame (e.g. Keychron Launcher/VIA traffic).
	ErrNotBatteryReport = errors.New("HID report is not a KC_GET_BATTERY packet")
	// ErrInvalidReport indicates a malformed or truncated battery report.
	ErrInvalidReport = errors.New("invalid KC_GET_BATTERY report")
)

// ConnectionMode describes how the keyboard is connected to the host.
type ConnectionMode string

const (
	ModeWired     ConnectionMode = "wired"
	ModeDongle    ConnectionMode = "dongle"
	ModeBluetooth ConnectionMode = "bluetooth"
	ModeNone      ConnectionMode = "none"
)

// ChargingState matches Keychron's firmware battery_get_charging_state values.
type ChargingState uint8

const (
	ChargingOff    ChargingState = 0
	ChargingActive ChargingState = 1
	ChargingFull   ChargingState = 2
)

// TransportCode matches Keychron's firmware get_transport() bitmask.
type TransportCode uint8

const (
	TransportUSB       TransportCode = 0x01
	TransportBluetooth TransportCode = 0x02
	TransportP24G      TransportCode = 0x04
)

// DeviceSpec describes a supported Keychron USB PID.
type DeviceSpec struct {
	PID      uint16
	Name     string
	Mode     ConnectionMode
	Priority int
}

var supportedDevices = map[uint16]DeviceSpec{
	// Prefer direct wired USB over the 2.4 GHz dongle when both are present.
	PIDK2HEISO: {
		PID:      PIDK2HEISO,
		Name:     "Keychron K2 HE",
		Mode:     ModeWired,
		Priority: 1,
	},
	PIDK2HEANSI: {
		PID:      PIDK2HEANSI,
		Name:     "Keychron K2 HE",
		Mode:     ModeWired,
		Priority: 1,
	},
	PIDK2HEJIS: {
		PID:      PIDK2HEJIS,
		Name:     "Keychron K2 HE",
		Mode:     ModeWired,
		Priority: 1,
	},
	PIDKeychronLink: {
		PID:      PIDKeychronLink,
		Name:     "Keychron K2 HE",
		Mode:     ModeDongle,
		Priority: 2,
	},
}

// Report represents a decoded 0xA4 battery telemetry packet.
type Report struct {
	Percent   int
	VoltageMV uint16
	Charging  ChargingState
	Transport TransportCode
	ModelID   uint8
}

// LookupDevice returns the hardware metadata for a supported Keychron PID.
func LookupDevice(pid uint16) (DeviceSpec, bool) {
	spec, ok := supportedDevices[pid]
	return spec, ok
}

// ModelName resolves the firmware KC_BATTERY_MODEL_ID byte to a human-readable model string.
func ModelName(modelID uint8, fallback string) string {
	switch modelID {
	case 1:
		return "Keychron K10 HE"
	case 2:
		return "Keychron Q1 HE"
	case 3:
		return "Keychron K2 HE"
	default:
		if fallback != "" {
			return fallback
		}
		return "Keychron Keyboard"
	}
}

// BuildBatteryRequest constructs a 33-byte Windows HID output report for KC_GET_BATTERY (0xA4).
func BuildBatteryRequest() [WindowsReportLength]byte {
	var buf [WindowsReportLength]byte
	buf[0] = 0x00
	buf[1] = CmdGetBattery
	return buf
}

// ParseBatteryReport validates and decodes a 33-byte Windows HID input report.
func ParseBatteryReport(buf []byte) (Report, error) {
	if len(buf) < WindowsReportLength {
		return Report{}, fmt.Errorf("%w: short report (%d bytes, want %d)", ErrInvalidReport, len(buf), WindowsReportLength)
	}
	if buf[0] != 0x00 {
		return Report{}, fmt.Errorf("%w: unexpected report ID 0x%02X", ErrNotBatteryReport, buf[0])
	}

	payload := buf[1:WindowsReportLength]
	switch payload[0] {
	case CmdUnsupported:
		return Report{}, ErrUnsupportedFirmware
	case CmdGetBattery:
	default:
		return Report{}, fmt.Errorf("%w: command 0x%02X", ErrNotBatteryReport, payload[0])
	}

	pct := int(payload[1])
	if pct > 100 {
		return Report{}, fmt.Errorf("%w: percent out of range (%d)", ErrInvalidReport, pct)
	}

	return Report{
		Percent:   pct,
		VoltageMV: binary.LittleEndian.Uint16(payload[2:4]),
		Charging:  ChargingState(payload[4]),
		Transport: TransportCode(payload[5]),
		ModelID:   payload[6],
	}, nil
}
