package batterypill

import (
	"testing"
	"time"
)

func TestComputePillRectBesideTrayNotify(t *testing.T) {
	taskbar := Rect{Left: 0, Top: 1392, Right: 5120, Bottom: 1440}
	tray := Rect{Left: 4860, Top: 1392, Right: 5120, Bottom: 1440}

	got := ComputePillRect(taskbar, tray, 148, 36, 8)
	if got.Right != 4852 {
		t.Fatalf("Right = %d, want 4852", got.Right)
	}
	if got.Left != 4704 {
		t.Fatalf("Left = %d, want 4704", got.Left)
	}
	if got.Top != 1398 || got.Bottom != 1434 {
		t.Fatalf("Top/Bottom = %d/%d, want 1398/1434", got.Top, got.Bottom)
	}
}

func TestComputePillRectFallbackAndLeftClamp(t *testing.T) {
	taskbar := Rect{Left: 0, Top: 1032, Right: 1920, Bottom: 1080}
	emptyTray := Rect{}

	got := ComputePillRect(taskbar, emptyTray, 140, 36, 8)
	if got.Right != 1700 || got.Left != 1560 {
		t.Fatalf("fallback rect = %+v, want Left=1560 Right=1700", got)
	}

	narrowTB := Rect{Left: 0, Top: 0, Right: 300, Bottom: 48}
	tinyTray := Rect{Left: 50, Top: 0, Right: 300, Bottom: 48}
	clamped := ComputePillRect(narrowTB, tinyTray, 140, 36, 8)
	if clamped.Left != 8 || clamped.Right != 148 {
		t.Fatalf("clamped rect = %+v, want Left=8 Right=148", clamped)
	}
}

func TestComputeRelativePillRect(t *testing.T) {
	taskbar := Rect{Left: 0, Top: 1392, Right: 5120, Bottom: 1440}
	tray := Rect{Left: 4860, Top: 1392, Right: 5120, Bottom: 1440}

	got := ComputeRelativePillRect(taskbar, tray, 148, 36, 8)
	if got.Left != 4704 || got.Top != 6 || got.Right != 4852 || got.Bottom != 42 {
		t.Fatalf("relative rect = %+v, want 4704,6 -> 4852,42", got)
	}
}

func TestAlertTrackerThresholdCooldownAndHysteresis(t *testing.T) {
	tracker := NewAlertTracker(DefaultAlertPolicy())
	t0 := time.Date(2026, 12, 9, 19, 0, 0, 0, time.UTC)

	kb16 := DeviceReading{Key: "keyboard", Name: "Keychron K2 HE", Percent: 16, Present: true}
	if ok, _, _ := tracker.Evaluate(t0, kb16); ok {
		t.Fatalf("expected no toast at 16%%")
	}

	kb15 := DeviceReading{Key: "keyboard", Name: "Keychron K2 HE", Percent: 15, Present: true}
	ok, title, body := tracker.Evaluate(t0.Add(time.Minute), kb15)
	if !ok || title != "Low Keyboard Battery (15%)" || body == "" {
		t.Fatalf("expected toast at 15%%, got ok=%v title=%q body=%q", ok, title, body)
	}

	// Still at 14% 5 minutes later -> suppressed by 30m cooldown.
	kb14 := DeviceReading{Key: "keyboard", Name: "Keychron K2 HE", Percent: 14, Present: true}
	if ok, _, _ := tracker.Evaluate(t0.Add(6*time.Minute), kb14); ok {
		t.Fatalf("expected toast cooldown suppression at +6m")
	}

	// 31 minutes after alert -> reminder toast fires.
	if ok, _, _ := tracker.Evaluate(t0.Add(32*time.Minute), kb14); !ok {
		t.Fatalf("expected reminder toast after 30m cooldown")
	}

	// Plugged in (charging) resets alert state; unplugging at 15% immediately alerts again.
	kbCharging := DeviceReading{Key: "keyboard", Name: "Keychron K2 HE", Percent: 15, Charging: true, Present: true}
	if ok, _, _ := tracker.Evaluate(t0.Add(33*time.Minute), kbCharging); ok {
		t.Fatalf("expected no toast while charging")
	}
	if ok, _, _ := tracker.Evaluate(t0.Add(34*time.Minute), kb15); !ok {
		t.Fatalf("expected toast again after charging reset and unplugging at 15%%")
	}

	// Stale reading must not fire.
	stale := DeviceReading{Key: "mouse", Name: "Razer Naga V2 Pro", Percent: 10, Stale: true, Present: true}
	if ok, _, _ := tracker.Evaluate(t0.Add(35*time.Minute), stale); ok {
		t.Fatalf("expected no toast for stale reading")
	}
}

func TestAccentColorsAndFormatPercent(t *testing.T) {
	pal := ThemePalette(true)
	if pal.Fill.A != 1 || pal.Border.A != 0 {
		t.Fatalf("resting backdrop = fill.A=%d border.A=%d, want 1 and 0", pal.Fill.A, pal.Border.A)
	}

	charging := DeviceReading{Present: true, Percent: 10, Charging: true}
	if got := AccentColor(charging, true, 15); got != pal.Text {
		t.Fatalf("charging text color = %+v, want %+v", got, pal.Text)
	}
	if got := IconColor(charging, true, 15); got != pal.Icon {
		t.Fatalf("charging icon color = %+v, want %+v", got, pal.Icon)
	}

	low := DeviceReading{Present: true, Percent: 15}
	if got := AccentColor(low, true, 15); got != pal.Low {
		t.Fatalf("low text color = %+v, want %+v", got, pal.Low)
	}
	if got := IconColor(low, true, 15); got != pal.Low {
		t.Fatalf("low icon color = %+v, want %+v", got, pal.Low)
	}

	warn := DeviceReading{Present: true, Percent: 25}
	if got := AccentColor(warn, true, 15); got != pal.Warn {
		t.Fatalf("warn color = %+v, want %+v", got, pal.Warn)
	}

	normal := DeviceReading{Present: true, Percent: 80}
	if got := AccentColor(normal, true, 15); got != pal.Text {
		t.Fatalf("normal text color = %+v, want %+v", got, pal.Text)
	}
	if got := IconColor(normal, true, 15); got != pal.Icon {
		t.Fatalf("normal icon color = %+v, want %+v", got, pal.Icon)
	}

	if got := FormatPercent(DeviceReading{Present: false}); got != "--" {
		t.Fatalf("absent format = %q, want --", got)
	}
	if got := FormatPercent(DeviceReading{Present: true, Percent: 64, Stale: true}); got != "~64%" {
		t.Fatalf("stale format = %q, want ~64%%", got)
	}
}

func TestCanvasDrawRoundedPillAndIcons(t *testing.T) {
	c := NewCanvas(120, 36)
	pal := ThemePalette(true)
	c.DrawRoundedPill(8, pal.Fill, pal.Border)

	// Extreme corner (0,0) should remain completely transparent (alpha == 0).
	if alpha := c.Pixels[3]; alpha != 0 {
		t.Fatalf("corner (0,0) alpha = %d, want 0", alpha)
	}

	// Center pixel should have fill alpha > 0.
	centerIdx := ((18 * c.Width) + 60) * 4
	if c.Pixels[centerIdx+3] == 0 {
		t.Fatalf("center pixel alpha = 0, want > 0")
	}

	c.DrawKeyboardIcon(10, 12, 16, 11, pal.Text)
	c.DrawMouseIcon(54, 11, 9, 13, pal.Charging)
	c.DrawBoltIcon(95, 12, 6, 11, pal.Charging)

	// Verify keyboard top border pixel got painted opaque.
	kbIdx := (12*c.Width + 12) * 4
	if c.Pixels[kbIdx+3] < 200 {
		t.Fatalf("keyboard icon pixel alpha = %d, want >= 200", c.Pixels[kbIdx+3])
	}
}
