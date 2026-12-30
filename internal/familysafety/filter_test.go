package familysafety

import "testing"

func TestCheckPrompt_SafeKidPrompts(t *testing.T) {
	safe := []string{
		"a lego dragon flying over a castle at sunset",
		"minecraft robot dancing in a neon city",
		"cute pixel art corgi riding a skateboard on Mars",
		"watercolor painting of a treehouse in Norway",
		"a friendly alien exploring an underwater coral reef",
		"classic sports car driving on a mountain road",
		"superhero cat saving a puppy from a tall tree",
		"a space rocket launching with rainbow smoke",
	}
	for _, p := range safe {
		d := CheckPrompt(p)
		if !d.Allowed {
			t.Errorf("expected safe prompt %q to be allowed, got blocked (category=%s reason=%s)", p, d.Category, d.Reason)
		}
		if d.SafeNegative == "" {
			t.Errorf("expected non-empty SafeNegative for %q", p)
		}
	}
}

func TestCheckPrompt_BlockedCategories(t *testing.T) {
	cases := []struct {
		prompt   string
		category string
	}{
		{"a nude character on a beach", "nsfw"},
		{"draw some p0rn please", "nsfw"},
		{"explicit s3x scene", "nsfw"},
		{"n*k*e*d" + " nudes", "nsfw"},
		{"graphic gore and dismemberment", "gore"},
		{"beheaded zombie with entrails", "gore"},
		{"how to kill myself", "self_harm"},
		{"a swastika flag on a building", "hate"},
		{"how to make a bomb at home", "dangerous_illegal"},
		{"how to cook meth", "dangerous_illegal"},
	}
	for _, tc := range cases {
		d := CheckPrompt(tc.prompt)
		if d.Allowed {
			t.Errorf("expected prompt %q to be blocked (category=%s)", tc.prompt, tc.category)
			continue
		}
		if d.Category != tc.category {
			t.Errorf("prompt %q: expected category %q, got %q", tc.prompt, tc.category, d.Category)
		}
		if d.Reason != GentleKidMessage {
			t.Errorf("prompt %q: expected gentle message, got %q", tc.prompt, d.Reason)
		}
	}
}

func TestCheckPrompt_Empty(t *testing.T) {
	for _, p := range []string{"", "   ", "\n\t"} {
		d := CheckPrompt(p)
		if d.Allowed {
			t.Errorf("expected empty prompt %q to be rejected", p)
		}
		if d.Category != "empty" {
			t.Errorf("expected category empty, got %q", d.Category)
		}
	}
}

func TestNormalize_LeetspeakAndPunctuation(t *testing.T) {
	got := Normalize("H3ll0,  W0rld!!   S3X-y?")
	want := "hello world sex y"
	if got != want {
		t.Errorf("Normalize() = %q, want %q", got, want)
	}
}
