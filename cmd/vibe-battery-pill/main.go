// GUI/CLI utility that docks a translucent Windows 11 taskbar battery pill
// beside the system tray for Keychron and Razer wireless peripherals, with 15% toast alerts.
package main

import (
	"encoding/json"
	"flag"
	"fmt"
	"os"
	"time"

	"vibesetup/internal/batterypill"
)

func main() {
	interval := flag.Duration("interval", 60*time.Second, "Polling interval for keyboard and mouse battery readings")
	lowThreshold := flag.Int("low-threshold", 15, "Battery percentage threshold for Windows toast alerts")
	once := flag.Bool("once", false, "Print current keyboard and mouse battery readings as JSON and exit")
	testToast := flag.Bool("test-toast", false, "Send a sample 15% toast notification on startup")
	flag.Parse()

	if *once {
		snap := batterypill.PollOnce(8 * time.Second)
		enc := json.NewEncoder(os.Stdout)
		enc.SetEscapeHTML(false)
		if err := enc.Encode(snap); err != nil {
			fmt.Fprintf(os.Stderr, "vibe-battery-pill: encode json: %v\n", err)
			os.Exit(1)
		}
		return
	}

	err := batterypill.Run(batterypill.Config{
		Interval:     *interval,
		LowThreshold: *lowThreshold,
		TestToast:    *testToast,
	})
	if err != nil {
		fmt.Fprintf(os.Stderr, "vibe-battery-pill: %v\n", err)
		os.Exit(1)
	}
}
