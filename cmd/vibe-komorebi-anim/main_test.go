package main

import (
	"reflect"
	"testing"
)

func TestReorderFlagsFirst(t *testing.T) {
	valueFlags := map[string]bool{
		"state-path": true,
		"komorebic":  true,
	}
	in := []string{"snappy", "--no-osd", "--state-path", `C:\tmp\state.json`}
	got := reorderFlagsFirst(in, valueFlags)
	want := []string{"--no-osd", "--state-path", `C:\tmp\state.json`, "snappy"}
	if !reflect.DeepEqual(got, want) {
		t.Fatalf("reorderFlagsFirst() = %#v, want %#v", got, want)
	}
}
