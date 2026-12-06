package main

import "testing"

func TestNumber(t *testing.T) {
	for v, want := range map[string]int64{
		"0.2.0":              200_000,
		"0.2.0.r5.gabc1234":  200_005,
		"0.0.0-dev.gabc1234": 1,
		"dev":                1,
	} {
		if got := number(v); got != want {
			t.Errorf("number(%q) = %d, want %d", v, got, want)
		}
	}
}
