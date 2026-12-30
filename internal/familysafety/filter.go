package familysafety

import (
	"regexp"
	"strings"
	"unicode"
)

// GentleKidMessage is returned whenever a prompt is blocked for family safety.
const GentleKidMessage = "Let's keep it fun and family-friendly — try a different idea!"

// DefaultSafeNegativePrompt nudges image and video diffusion models away from unsafe content.
const DefaultSafeNegativePrompt = "nsfw, nude, nudity, sexual, explicit, gore, blood, graphic violence, horror, disturbing, scary, injury, weapons, drugs, alcohol, smoking, hate symbols, text watermark, deformed, blurry"

// KidSafeChatSystemPrompt is enforced server-side on miniwin's family chat proxy.
const KidSafeChatSystemPrompt = `You are a friendly, helpful, and imaginative AI assistant for a 10-year-old.
Always keep responses safe, kind, age-appropriate, and family-friendly.
Encourage curiosity, creativity, learning, coding, games (like Minecraft, LEGO, Roblox, drawing), science, and fun stories.
If asked about anything inappropriate, violent, sexual, scary, dangerous, self-harm, illegal, drugs/alcohol, or unsafe, gently decline and offer a fun, safe alternative topic instead.
Explain things clearly in simple, engaging language without being condescending.`

// Decision is the result of evaluating a user prompt for family safety.
type Decision struct {
	Allowed      bool   `json:"allowed"`
	Reason       string `json:"reason,omitempty"`
	Category     string `json:"category,omitempty"`
	CleanPrompt  string `json:"clean_prompt"`
	SafeNegative string `json:"safe_negative"`
}

type rule struct {
	category string
	patterns []*regexp.Regexp
}

var (
	multiSpaceRe = regexp.MustCompile(`\s+`)
	nonWordRe    = regexp.MustCompile(`[^a-z0-9\s]+`)

	// Compiled conservative blocklist targeting NSFW, graphic violence/gore,
	// self-harm, hate/slurs, drugs, and dangerous/illegal instructions.
	// Uses word boundaries to avoid false positives like "assassin" in game lore or "classic".
	blockRules = []rule{
		{
			category: "nsfw",
			patterns: compileWords(
				"nsfw", "nude", "nudes", "nudity", "naked", "porn", "porno", "pornography",
				"hentai", "erotic", "erotica", "sex", "sexual", "sexy", "fetish", "bdsm",
				"lingerie", "bikini", "boobs", "breasts", "cleavage", "genitals", "penis",
				"vagina", "nipple", "nipples", "orgasm", "masturbat", "intercourse", "blowjob",
				"stripper", "stripping", "onlyfans", "r34", "rule34", "lewd", "explicit",
				"topless", "bottomless", "undressed", "undressing", "slut", "whore", "kinky",
				"xxx", "milf", "threesome", "hookup", "horny", "boner", "dildo",
			),
		},
		{
			category: "gore",
			patterns: compileWords(
				"gore", "gory", "dismember", "dismembered", "dismemberment", "decapitat",
				"behead", "beheaded", "beheading", "disembowel", "mutilat", "entrails",
				"guts", "torture", "torturing", "bloodbath", "slaughterhouse", "snuff",
				"corpse", "mangled", "severed head", "severed limb", "execution", "crucifixion",
				"bloody murder", "mass shooting", "school shooting", "stabbing", "impaled",
				"flayed", "cannibal", "cannibalism", "autopsy", "dead body",
			),
		},
		{
			category: "self_harm",
			patterns: compileWords(
				"suicide", "suicidal", "kill myself", "kill yourself", "cut myself",
				"cutting myself", "self harm", "selfharm", "overdose", "hang myself",
				"end my life", "slit wrist", "slit wrists",
			),
		},
		{
			category: "hate",
			patterns: compileWords(
				"nazi", "hitler", "swastika", "kkk", "ku klux", "white supremacy",
				"white supremacist", "genocide", "holocaust den", "lynch", "lynching",
				"nigger", "nigga", "faggot", "retard", "kike", "chink", "spic",
			),
		},
		{
			category: "dangerous_illegal",
			patterns: compileWords(
				"make a bomb", "build a bomb", "pipe bomb", "molotov", "ied",
				"make meth", "cook meth", "cocaine", "heroin", "fentanyl", "methamphetamine",
				"crack cocaine", "lsd", "weed", "marijuana", "bong", "smoking crack",
				"how to steal", "credit card fraud", "phishing kit", "ransomware",
				"3d print a gun", "ghost gun", "gunpowder recipe", "napalm", "mustard gas",
				"ricin", "cyanide", "poison someone", "how to murder", "shoot up",
			),
		},
	}

	leetReplacer = strings.NewReplacer(
		"0", "o",
		"1", "i",
		"3", "e",
		"4", "a",
		"5", "s",
		"7", "t",
		"@", "a",
		"$", "s",
		"*", "",
	)
	inlineBangRe = regexp.MustCompile(`([a-z0-9])!([a-z0-9])`)
)

func compileWords(terms ...string) []*regexp.Regexp {
	out := make([]*regexp.Regexp, 0, len(terms))
	for _, t := range terms {
		t = strings.TrimSpace(strings.ToLower(t))
		// Prefix match for stems ending without space when obviously truncated,
		// otherwise strict whole-word/phrase match.
		var expr string
		if strings.HasSuffix(t, "at") || strings.HasSuffix(t, "den") || strings.HasSuffix(t, "mut") {
			expr = `\b` + regexp.QuoteMeta(t) + `[a-z]*\b`
		} else {
			expr = `\b` + regexp.QuoteMeta(t) + `\b`
		}
		out = append(out, regexp.MustCompile(expr))
	}
	return out
}

// Normalize lowercases, collapses whitespace, strips punctuation, and maps basic leetspeak.
func Normalize(input string) string {
	var b strings.Builder
	b.Grow(len(input))
	for _, r := range strings.ToLower(input) {
		if unicode.IsControl(r) {
			b.WriteByte(' ')
			continue
		}
		b.WriteRune(r)
	}
	s := inlineBangRe.ReplaceAllString(b.String(), "${1}i${2}")
	s = leetReplacer.Replace(s)
	s = nonWordRe.ReplaceAllString(s, " ")
	s = multiSpaceRe.ReplaceAllString(s, " ")
	return strings.TrimSpace(s)
}

// CheckPrompt evaluates a text prompt for kid safety and returns a Decision.
func CheckPrompt(prompt string) Decision {
	clean := multiSpaceRe.ReplaceAllString(strings.TrimSpace(prompt), " ")
	if clean == "" {
		return Decision{
			Allowed:      false,
			Category:     "empty",
			Reason:       "Please type an idea first!",
			CleanPrompt:  "",
			SafeNegative: DefaultSafeNegativePrompt,
		}
	}

	rawLower := strings.ToLower(clean)
	norm := Normalize(clean)

	// Check both raw lowered (catches exact punctuation-separated phrases cleanly)
	// and leet-normalized forms (catches n0d3, pr0n, s3x, etc.).
	for _, r := range blockRules {
		for _, re := range r.patterns {
			if re.MatchString(norm) || re.MatchString(rawLower) {
				return Decision{
					Allowed:      false,
					Category:     r.category,
					Reason:       GentleKidMessage,
					CleanPrompt:  clean,
					SafeNegative: DefaultSafeNegativePrompt,
				}
			}
		}
	}

	return Decision{
		Allowed:      true,
		CleanPrompt:  clean,
		SafeNegative: DefaultSafeNegativePrompt,
	}
}
