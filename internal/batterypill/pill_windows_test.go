//go:build windows

package batterypill

import (
	"testing"
	"unsafe"
)

func TestNotifyIconDataWStructSize(t *testing.T) {
	if got := unsafe.Sizeof(notifyIconDataW{}); got != 976 {
		t.Fatalf("sizeof(notifyIconDataW) = %d, want 976", got)
	}
}
