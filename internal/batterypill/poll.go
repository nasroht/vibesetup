package batterypill

import (
	"sync"
	"time"

	"vibesetup/internal/keychronbattery"
	"vibesetup/internal/razerbattery"
)

// PollOnce queries the Keychron keyboard and Razer mouse HID endpoints in parallel.
func PollOnce(dongleWait time.Duration) Snapshot {
	if dongleWait <= 0 {
		dongleWait = 8 * time.Second
	}

	snap := Snapshot{
		Keyboard: DeviceReading{Key: "keyboard", Name: "Keychron K2 HE"},
		Mouse:    DeviceReading{Key: "mouse", Name: "Razer Naga V2 Pro"},
	}

	var wg sync.WaitGroup
	wg.Add(2)

	go func() {
		defer wg.Done()
		transport, err := keychronbattery.NewPlatformTransport()
		if err != nil {
			return
		}
		reader := &keychronbattery.Reader{
			Transport:  transport,
			DongleWait: dongleWait,
		}
		reading, present, err := reader.Read()
		if err != nil || !present {
			return
		}
		snap.Keyboard = DeviceReading{
			Key:      "keyboard",
			Name:     reading.Device,
			Percent:  reading.Percent,
			Charging: reading.Charging,
			Stale:    reading.Stale,
			Present:  true,
			Detail:   reading.Detail,
		}
	}()

	go func() {
		defer wg.Done()
		transport, err := razerbattery.NewPlatformTransport()
		if err != nil {
			return
		}
		reader := &razerbattery.Reader{
			Transport: transport,
		}
		reading, present, err := reader.Read()
		if err != nil || !present {
			return
		}
		snap.Mouse = DeviceReading{
			Key:      "mouse",
			Name:     reading.Device,
			Percent:  reading.Percent,
			Charging: reading.Charging,
			Stale:    reading.Stale,
			Present:  true,
			Detail:   reading.Detail,
		}
	}()

	wg.Wait()
	snap.UpdatedAt = time.Now().UTC()
	return snap
}
