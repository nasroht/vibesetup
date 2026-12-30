package batterypill

import "time"

// DeviceReading holds a normalized peripheral battery snapshot for rendering and alerts.
type DeviceReading struct {
	Key      string `json:"key"`
	Name     string `json:"name"`
	Percent  int    `json:"percent"`
	Charging bool   `json:"charging"`
	Stale    bool   `json:"stale"`
	Present  bool   `json:"present"`
	Detail   string `json:"detail"`
}

// Snapshot holds the latest readings for both keyboard and mouse.
type Snapshot struct {
	Keyboard  DeviceReading `json:"keyboard"`
	Mouse     DeviceReading `json:"mouse"`
	UpdatedAt time.Time     `json:"updated_at"`
}

// Rect represents screen coordinates in pixels.
type Rect struct {
	Left   int32
	Top    int32
	Right  int32
	Bottom int32
}

// Width returns the rectangle width in pixels.
func (r Rect) Width() int32 {
	if r.Right <= r.Left {
		return 0
	}
	return r.Right - r.Left
}

// Height returns the rectangle height in pixels.
func (r Rect) Height() int32 {
	if r.Bottom <= r.Top {
		return 0
	}
	return r.Bottom - r.Top
}

// ComputePillRect anchors a pill of size pillW x pillH directly to the left of trayNotify,
// vertically centered inside taskbar, with a fallback offset when trayNotify is unavailable.
func ComputePillRect(taskbar, trayNotify Rect, pillW, pillH, gapPx int32) Rect {
	if pillW < 1 {
		pillW = 1
	}
	if pillH < 1 {
		pillH = 1
	}
	tbH := taskbar.Height()
	if tbH < pillH {
		tbH = pillH
	}
	top := taskbar.Top + (tbH-pillH)/2
	bottom := top + pillH

	right := trayNotify.Left - gapPx
	if trayNotify.Width() <= 0 || trayNotify.Left <= taskbar.Left {
		right = taskbar.Right - 220
	}
	left := right - pillW
	if left < taskbar.Left+8 {
		left = taskbar.Left + 8
		right = left + pillW
	}

	return Rect{
		Left:   left,
		Top:    top,
		Right:  right,
		Bottom: bottom,
	}
}

// ComputeRelativePillRect returns ComputePillRect translated into Shell_TrayWnd client coordinates.
func ComputeRelativePillRect(taskbar, trayNotify Rect, pillW, pillH, gapPx int32) Rect {
	abs := ComputePillRect(taskbar, trayNotify, pillW, pillH, gapPx)
	return Rect{
		Left:   abs.Left - taskbar.Left,
		Top:    abs.Top - taskbar.Top,
		Right:  abs.Right - taskbar.Left,
		Bottom: abs.Bottom - taskbar.Top,
	}
}

// ColorRGBA stores straight (unpremultiplied) 8-bit RGBA color channels.
type ColorRGBA struct {
	R uint8
	G uint8
	B uint8
	A uint8
}

// Palette defines the pill surface and state accent colors for a Windows taskbar theme.
type Palette struct {
	Fill        ColorRGBA
	Border      ColorRGBA
	HoverFill   ColorRGBA
	HoverBorder ColorRGBA
	Divider     ColorRGBA
	Text        ColorRGBA
	Icon        ColorRGBA
	Muted       ColorRGBA
	Charging    ColorRGBA
	Warn        ColorRGBA
	Low         ColorRGBA
}

// ThemePalette returns the dark or light Windows 11 taskbar palette.
func ThemePalette(darkMode bool) Palette {
	if darkMode {
		return Palette{
			Fill:        ColorRGBA{R: 255, G: 255, B: 255, A: 1},
			Border:      ColorRGBA{R: 255, G: 255, B: 255, A: 0},
			HoverFill:   ColorRGBA{R: 255, G: 255, B: 255, A: 18},
			HoverBorder: ColorRGBA{R: 255, G: 255, B: 255, A: 28},
			Divider:     ColorRGBA{R: 255, G: 255, B: 255, A: 32},
			Text:        ColorRGBA{R: 245, G: 245, B: 245, A: 255},
			Icon:        ColorRGBA{R: 204, G: 204, B: 204, A: 255},
			Muted:       ColorRGBA{R: 163, G: 163, B: 173, A: 255},
			Charging:    ColorRGBA{R: 110, G: 231, B: 183, A: 255},
			Warn:        ColorRGBA{R: 252, G: 211, B: 77, A: 255},
			Low:         ColorRGBA{R: 248, G: 113, B: 113, A: 255},
		}
	}
	return Palette{
		Fill:        ColorRGBA{R: 0, G: 0, B: 0, A: 1},
		Border:      ColorRGBA{R: 0, G: 0, B: 0, A: 0},
		HoverFill:   ColorRGBA{R: 0, G: 0, B: 0, A: 14},
		HoverBorder: ColorRGBA{R: 0, G: 0, B: 0, A: 26},
		Divider:     ColorRGBA{R: 0, G: 0, B: 0, A: 28},
		Text:        ColorRGBA{R: 26, G: 26, B: 26, A: 255},
		Icon:        ColorRGBA{R: 63, G: 63, B: 70, A: 255},
		Muted:       ColorRGBA{R: 102, G: 102, B: 112, A: 255},
		Charging:    ColorRGBA{R: 22, G: 163, B: 74, A: 255},
		Warn:        ColorRGBA{R: 180, G: 83, B: 9, A: 255},
		Low:         ColorRGBA{R: 220, G: 38, B: 38, A: 255},
	}
}

// AccentColor picks the text color for a reading; charging keeps crisp Text so only the bolt is tinted.
func AccentColor(r DeviceReading, darkMode bool, lowThreshold int) ColorRGBA {
	pal := ThemePalette(darkMode)
	if !r.Present || r.Stale {
		return pal.Muted
	}
	if r.Charging {
		return pal.Text
	}
	if r.Percent <= lowThreshold {
		return pal.Low
	}
	if r.Percent <= 25 {
		return pal.Warn
	}
	return pal.Text
}

// IconColor picks the icon color for a reading using monochrome Icon in normal/charging states.
func IconColor(r DeviceReading, darkMode bool, lowThreshold int) ColorRGBA {
	pal := ThemePalette(darkMode)
	if !r.Present || r.Stale {
		return pal.Muted
	}
	if r.Charging {
		return pal.Icon
	}
	if r.Percent <= lowThreshold {
		return pal.Low
	}
	if r.Percent <= 25 {
		return pal.Warn
	}
	return pal.Icon
}

// FormatPercent formats a compact battery percentage label for the taskbar pill.
func FormatPercent(r DeviceReading) string {
	if !r.Present {
		return "--"
	}
	return formatIntPercent(r.Percent, r.Stale)
}

func formatIntPercent(p int, stale bool) string {
	if p < 0 {
		p = 0
	}
	if p > 100 {
		p = 100
	}
	prefix := ""
	if stale {
		prefix = "~"
	}
	return prefix + itoa(p) + "%"
}

func itoa(v int) string {
	if v == 0 {
		return "0"
	}
	var buf [12]byte
	i := len(buf)
	for v > 0 {
		i--
		buf[i] = byte('0' + v%10)
		v /= 10
	}
	return string(buf[i:])
}
