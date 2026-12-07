package main

import "testing"

// The Run-key value is a Windows command line: the path goes in double
// quotes as it is, without Go escaping of backslashes or unusual runes.
func TestAutostartCommand(t *testing.T) {
	exe := `C:\Users\Иван` + "\u00a0" + `Петров\AppData\Local\adrop\adrop-daemon.exe`
	want := `"` + exe + `" daemon`
	if got := autostartCommand(exe); got != want {
		t.Fatalf("autostartCommand = %q, want %q", got, want)
	}
}
