package routeevidence

import (
	"context"
	"encoding/json"
	"io"
	"net/http"
	"strings"
	"testing"
)

type transport func(*http.Request) (*http.Response, error)

func (f transport) RoundTrip(r *http.Request) (*http.Response, error) { return f(r) }
func reply(body string) *http.Response {
	return &http.Response{StatusCode: 200, Header: make(http.Header), Body: io.NopCloser(strings.NewReader(body))}
}
func fixture() Input {
	return Input{RequestedModel: "vibe-fast", ResponseModel: "vibe-fast", ResponseID: "gen-fixture",
		Headers: map[string]string{"X-LiteLLM-Call-ID": "call-fixture", "x-litellm-model-id": "deployment-fixture",
			"x-litellm-attempted-fallbacks": "1", "x-litellm-attempted-retries": "0",
			"x-litellm-model-api-base": "https://openrouter.ai/api/v1?token=private",
			"x-litellm-response-cost":  "0.04982"}}
}
func collector(f transport) Collector {
	return Collector{GatewayURL: "http://gateway.invalid/v1", GatewayKey: "fixture-gateway",
		OpenRouterKey: "fixture-provider", HTTP: &http.Client{Transport: f}}
}
func modelInfo(model string) string {
	b, _ := json.Marshal(map[string]any{"data": []any{map[string]any{
		"model_info":     map[string]string{"id": "deployment-fixture"},
		"litellm_params": map[string]string{"model": model, "api_key": "never-output-this"}}}})
	return string(b)
}

func TestAliasAloneDoesNotVerifyOrLookup(t *testing.T) {
	c := collector(func(*http.Request) (*http.Response, error) { t.Fatal("unexpected HTTP"); return nil, nil })
	e := c.Collect(context.Background(), Input{ResponseModel: "gemini-architect"})
	if e.Verification != "unverified" || e.Backend != "unverified" || e.Fallbacks != nil {
		t.Fatal(e)
	}
}
func TestAllFamiliesUseSelectedDeploymentNotRequestedAlias(t *testing.T) {
	for _, model := range []string{"openai/qwen3-14b", "chatgpt/gpt-6.1-sol", "chatgpt/gpt-6-astra",
		"openrouter/google/gemini-3.8-flash", "openrouter/google/gemini-4-argon",
		"openrouter/perplexity/sonar", "openai/text-embedding-nomic-embed-text-v1.5"} {
		t.Run(model, func(t *testing.T) {
			calls := 0
			c := collector(func(r *http.Request) (*http.Response, error) {
				calls++
				if r.Method != "GET" || r.URL.String() != "http://gateway.invalid/v1/model/info?litellm_model_id=deployment-fixture" {
					t.Fatal(r.Method, r.URL)
				}
				if r.Header.Get("Authorization") != "Bearer fixture-gateway" || r.Body != nil {
					t.Fatal("invalid metadata request")
				}
				return reply(modelInfo(model)), nil
			})
			c.OpenRouterKey = ""
			e := c.Collect(context.Background(), fixture())
			if calls != 1 || e.Verification != "gateway-confirmed" || e.Backend != model || *e.Fallbacks != 1 || *e.Retries != 0 {
				t.Fatal(e, calls)
			}
			b, _ := json.Marshal(e)
			if strings.Contains(string(b), "private") || strings.Contains(string(b), "never-output") {
				t.Fatal("metadata leaked")
			}
			if e.APIBase != "https://openrouter.ai" {
				t.Fatal(e.APIBase)
			}
		})
	}
}
func TestProviderConfirmationRequiresMatchingGenerationAndModel(t *testing.T) {
	for _, tc := range []struct{ body, status, reason string }{
		{`{"data":{"id":"gen-fixture","model":"google/gemini-4-argon","provider_name":"Google","total_cost":0.04982}}`, "provider-confirmed", ""},
		{`{"data":{"id":"gen-other","model":"google/gemini-4-argon","provider_name":"Google"}}`, "gateway-confirmed", "provider_record_mismatch"},
		{`{"data":{"id":"gen-fixture","model":"google/other-model","provider_name":"Google"}}`, "gateway-confirmed", "provider_record_mismatch"},
		{`{"data":{"id":"gen-fixture","model":"google/gemini-4-argon","provider_name":""}}`, "gateway-confirmed", "provider_record_mismatch"},
	} {
		t.Run(tc.reason+tc.body, func(t *testing.T) {
			calls := 0
			c := collector(func(r *http.Request) (*http.Response, error) {
				calls++
				if r.URL.Host == "gateway.invalid" {
					return reply(modelInfo("openrouter/google/gemini-4-argon")), nil
				}
				if r.URL.String() != "https://openrouter.ai/api/v1/generation?id=gen-fixture" ||
					r.Method != "GET" || r.Header.Get("Authorization") != "Bearer fixture-provider" || r.Body != nil {
					t.Fatal("unexpected provider request", r.URL)
				}
				return reply(tc.body), nil
			})
			e := c.Collect(context.Background(), fixture())
			if calls != 2 || e.Verification != tc.status || e.Reason != tc.reason {
				t.Fatal(e, calls)
			}
			if tc.status == "provider-confirmed" && (e.Provider != "Google" || e.ProviderCost == nil) {
				t.Fatal(e)
			}
		})
	}
}
func TestDeniedMalformedAmbiguousOrStaleMetadataDoesNotConfirm(t *testing.T) {
	for _, body := range []string{
		"invalid json", `{"data":[]}`,
		`{"data":[{"model_info":{"id":"other"},"litellm_params":{"model":"chatgpt/model"}}]}`,
		`{"data":[{"model_info":{"id":"deployment-fixture"},"litellm_params":{"model":"one"}},{"model_info":{"id":"deployment-fixture"},"litellm_params":{"model":"two"}}]}`,
	} {
		c := collector(func(*http.Request) (*http.Response, error) { return reply(body), nil })
		if e := c.Collect(context.Background(), fixture()); e.Verification != "unverified" || e.Backend != "unverified" {
			t.Fatal(e)
		}
	}
	for _, status := range []int{401, 403, 404, 429, 500} {
		calls := 0
		c := collector(func(*http.Request) (*http.Response, error) {
			calls++
			r := reply("secret error body")
			r.StatusCode = status
			return r, nil
		})
		e := c.Collect(context.Background(), fixture())
		if calls != 1 || e.Verification != "unverified" || e.Reason != "deployment_lookup_unavailable" {
			t.Fatal(e)
		}
	}
}
func TestUnknownCountsAndSensitiveURLs(t *testing.T) {
	for _, s := range []string{"", "-1", "x", "9999999999999999999999"} {
		in := fixture()
		in.Headers["x-litellm-attempted-fallbacks"] = s
		in.Headers["x-litellm-response-cost"] = "NaN"
		in.Headers["x-litellm-model-api-base"] = "https://user:password@example.invalid/private?secret=yes"
		e := Observe(in)
		if e.Fallbacks != nil || e.GatewayCost != nil || e.APIBase != "" {
			t.Fatal(e)
		}
	}
}
func TestMissingIDDoesNotInventZeroFallbacksOrUseRequestedModel(t *testing.T) {
	in := fixture()
	delete(in.Headers, "x-litellm-model-id")
	delete(in.Headers, "x-litellm-attempted-fallbacks")
	c := collector(func(*http.Request) (*http.Response, error) { t.Fatal("unexpected metadata request"); return nil, nil })
	e := c.Collect(context.Background(), in)
	if e.Verification != "unverified" || e.Fallbacks != nil {
		t.Fatal(e)
	}
}
func TestRedirectAndCancellationDoNotRetryOrExposeCredentials(t *testing.T) {
	calls := 0
	c := collector(func(r *http.Request) (*http.Response, error) {
		calls++
		out := reply("")
		out.StatusCode = 302
		out.Header.Set("Location", "https://attacker.invalid/")
		return out, nil
	})
	e := c.Collect(context.Background(), fixture())
	if calls != 1 || e.Verification != "unverified" {
		t.Fatal(e, calls)
	}
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	c = collector(func(r *http.Request) (*http.Response, error) { return nil, r.Context().Err() })
	if e = c.Collect(ctx, fixture()); e.Verification != "unverified" {
		t.Fatal(e)
	}
}
func TestResponseHeadersCannotChooseLookupDestination(t *testing.T) {
	in := fixture()
	in.Headers["x-litellm-model-api-base"] = "https://attacker.invalid"
	c := collector(func(r *http.Request) (*http.Response, error) {
		if r.URL.Host != "gateway.invalid" {
			t.Fatal("untrusted response selected lookup destination")
		}
		return reply(modelInfo("openai/qwen3-14b")), nil
	})
	if e := c.Collect(context.Background(), in); e.Verification != "gateway-confirmed" {
		t.Fatal(e)
	}
}
