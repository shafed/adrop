package version

import "testing"

func TestCode(t *testing.T) {
	for _, tc := range []struct {
		v    string
		want int64
	}{
		{"0.2.0", 200_000},
		{"v0.2.0", 200_000},
		{"1.2.3", 10_203_000},
		{"0.2.0.r5.gabc1234", 200_005},
		{"0.2.0.r5000.gabc1234", 200_999},
		{"0.2.0.gabc1234", 200_000},
		{"0.0.0-dev.gabc1234", 0},
		{"dev", 0},
		{"", 0},
		{"1.2", 0},
		{"a.b.c", 0},
		{"1.-2.3", 0},
	} {
		if got := Code(tc.v); got != tc.want {
			t.Errorf("Code(%q) = %d, want %d", tc.v, got, tc.want)
		}
	}
}

func TestCodeOrders(t *testing.T) {
	order := []string{"dev", "0.0.0-dev.gabc", "0.1.0", "0.1.0.r1.gabc", "0.1.0.r999.gabc", "0.1.1", "0.2.0", "1.0.0"}
	for i := 1; i < len(order); i++ {
		a, b := Code(order[i-1]), Code(order[i])
		if a > b || (a == b && a != 0) {
			t.Errorf("%s (%d) is not older than %s (%d)", order[i-1], a, order[i], b)
		}
	}
}

func TestShown(t *testing.T) {
	if got := Shown("v0.2.0"); got != "0.2.0" {
		t.Errorf("Shown(v0.2.0) = %q", got)
	}
	if got := Shown("0.2.0"); got != "0.2.0" {
		t.Errorf("Shown(0.2.0) = %q", got)
	}
}
