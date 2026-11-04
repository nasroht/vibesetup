// Credential helper: stdout is consumed only by the configured client auth pipe.
package main

import (
	"fmt"
	"os"
	"vibesetup/internal/gatewayauth"
)

func main() {
	key := gatewayauth.Key()
	if key == "" {
		fmt.Fprintln(os.Stderr, "gateway credential unavailable")
		os.Exit(1)
	}
	fmt.Print(key)
}
