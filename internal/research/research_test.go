package research

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"reflect"
	"strings"
	"testing"
)

func TestTavilySearchPrecedesLocalGemmaAndPreservesSources(t *testing.T) {
	var calls []string
	w := Workflow{
		Search: func(context.Context, string) (string, error) {
			calls = append(calls, "tavily")
			return "Source: https://example.org/release", nil
		},
		Chat: func(_ context.Context, model string, m []Message) (Answer, error) {
			calls = append(calls, model)
			if model != "vibe-research" {
				t.Fatalf("unexpected model %q", model)
			}
			if !strings.Contains(m[1].Content, "https://example.org/release") {
				t.Fatal("evidence lost")
			}
			return Answer{Text: "Summary", Model: "gemma-4-26b-a4b"}, nil
		},
	}
	r, err := w.Run(context.Background(), "release?", "")
	if err != nil || !reflect.DeepEqual(calls, []string{"tavily", "vibe-research"}) || len(r.Sources) != 1 || r.FallbackReason != "" {
		t.Fatalf("%+v %v %v", r, err, calls)
	}
}

func TestQualityConcernIsForwardedToSynthesis(t *testing.T) {
	w := Workflow{
		Search: func(context.Context, string) (string, error) {
			return "Source: https://example.org/release", nil
		},
		Chat: func(_ context.Context, model string, m []Message) (Answer, error) {
			if model != "vibe-research" {
				t.Fatal(model)
			}
			if !strings.Contains(m[1].Content, "Focus / retry guidance: focus on primary changelog") {
				t.Fatalf("expected focus guidance in prompt, got %q", m[1].Content)
			}
			return Answer{Text: "Refined summary", Model: "gemma-4-26b-a4b"}, nil
		},
	}
	r, err := w.Run(context.Background(), "release?", "focus on primary changelog")
	if err != nil || r.FallbackReason != "focus on primary changelog" || len(r.Sources) != 1 {
		t.Fatalf("%+v %v", r, err)
	}
}

func TestSearchFailureDoesNotSynthesize(t *testing.T) {
	for _, text := range []string{"", "No evidence", "https://user:pass@example.org/secret"} {
		w := Workflow{
			Chat: func(context.Context, string, []Message) (Answer, error) {
				t.Fatal("synthesis without sources")
				return Answer{}, nil
			},
			Search: func(context.Context, string) (string, error) { return text, nil },
		}
		if _, err := w.Run(context.Background(), "question", ""); err == nil {
			t.Fatal("expected failure")
		}
	}
	wErr := Workflow{
		Chat: func(context.Context, string, []Message) (Answer, error) {
			t.Fatal("synthesis after search error")
			return Answer{}, nil
		},
		Search: func(context.Context, string) (string, error) { return "", errors.New("tavily down") },
	}
	if _, err := wErr.Run(context.Background(), "question", ""); err == nil {
		t.Fatal("expected failure")
	}
}

func TestCancelledRequestDoesNotSearchOrSynthesize(t *testing.T) {
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	w := Workflow{
		Chat: func(context.Context, string, []Message) (Answer, error) {
			t.Fatal("cancelled synthesis")
			return Answer{}, nil
		},
		Search: func(context.Context, string) (string, error) {
			t.Fatal("cancelled search")
			return "", nil
		},
	}
	if _, err := w.Run(ctx, "question", ""); err == nil {
		t.Fatal("expected cancellation")
	}
}

type roundTrip func(*http.Request) (*http.Response, error)

func TestSourceParenthesesArePreserved(t *testing.T) {
	got := Sources("[Release](https://example.org/Version_(release)) and https://example.org/Version_(release)")
	if !reflect.DeepEqual(got, []string{"https://example.org/Version_(release)"}) {
		t.Fatal(got)
	}
}

func TestSourceCitationSuffixIsRemoved(t *testing.T) {
	got := Sources("Official notes: https://go.dev/doc/go1.27.[1][7]")
	if !reflect.DeepEqual(got, []string{"https://go.dev/doc/go1.27"}) {
		t.Fatal(got)
	}
}

func (f roundTrip) RoundTrip(r *http.Request) (*http.Response, error) { return f(r) }

func TestGatewayUsesStrictLocalRouteAndRejectsOtherModels(t *testing.T) {
	g := Gateway{BaseURL: "http://miniwin:4000/v1/", Key: "fixture", Client: &http.Client{Transport: roundTrip(func(r *http.Request) (*http.Response, error) {
		var payload map[string]any
		if err := json.NewDecoder(r.Body).Decode(&payload); err != nil {
			t.Fatal(err)
		}
		if payload["disable_fallbacks"] != true || payload["model"] != "vibe-research" {
			t.Fatal(payload)
		}
		if r.URL.Path != "/v1/chat/completions" || r.Header.Get("Authorization") != "Bearer fixture" {
			t.Fatal("request contract")
		}
		return &http.Response{StatusCode: 200, Body: io.NopCloser(strings.NewReader(`{"model":"google/gemma-4-26b-a4b","choices":[{"message":{"content":"Answer [1]"}}],"citations":["https://example.org/release"],"usage":{"total_tokens":12}}`))}, nil
	})}}
	a, err := g.Chat(context.Background(), "vibe-research", []Message{{"user", "query"}})
	if err != nil || a.Model != "google/gemma-4-26b-a4b" || len(a.Sources) != 1 || len(a.Usage) == 0 {
		t.Fatalf("%+v %v", a, err)
	}
	if _, err := g.Chat(context.Background(), "gpt-sol-architect", []Message{{"user", "query"}}); err == nil {
		t.Fatal("expected unsupported model error")
	}
}

func TestGatewayDoesNotEchoUpstreamSecrets(t *testing.T) {
	g := Gateway{BaseURL: "http://miniwin:4000/v1", Client: &http.Client{Transport: roundTrip(func(*http.Request) (*http.Response, error) {
		return &http.Response{StatusCode: 401, Body: io.NopCloser(strings.NewReader("sensitive upstream body"))}, nil
	})}}
	_, err := g.Chat(context.Background(), "vibe-research", nil)
	if err == nil || strings.Contains(err.Error(), "sensitive") {
		t.Fatal(err)
	}
}

func TestGatewayRetainsCitationAnnotations(t *testing.T) {
	g := Gateway{BaseURL: "http://miniwin:4000/v1", Client: &http.Client{Transport: roundTrip(func(*http.Request) (*http.Response, error) {
		return &http.Response{StatusCode: 200, Body: io.NopCloser(strings.NewReader(`{"model":"google/gemma-4-26b-a4b","choices":[{"message":{"content":"Answer [1]","annotations":[{"type":"url_citation","url_citation":{"url":"https://go.dev/blog/release"}}]}}]}`))}, nil
	})}}
	a, err := g.Chat(context.Background(), "vibe-research", nil)
	if err != nil || !reflect.DeepEqual(a.Sources, []string{"https://go.dev/blog/release"}) {
		t.Fatalf("%+v %v", a, err)
	}
}

func TestResearchRoutingEvidenceDoesNotGenerateAnotherAnswer(t *testing.T) {
	for _, lookupStatus := range []int{200, 403} {
		t.Run(fmt.Sprint(lookupStatus), func(t *testing.T) {
			posts, gets := 0, 0
			g := Gateway{BaseURL: "http://gateway.invalid/v1", Key: "fixture", Client: &http.Client{Transport: roundTrip(func(r *http.Request) (*http.Response, error) {
				if r.Method == http.MethodPost {
					posts++
					h := make(http.Header)
					h.Set("x-litellm-call-id", "call-fixture")
					h.Set("x-litellm-model-id", "deployment-fixture")
					return &http.Response{StatusCode: 200, Header: h, Body: io.NopCloser(strings.NewReader(`{"model":"vibe-research","choices":[{"message":{"content":"Original answer https://example.org"}}]}`))}, nil
				}
				gets++
				if r.URL.Path != "/v1/model/info" || r.Method != http.MethodGet {
					t.Fatal("unexpected request", r.Method, r.URL)
				}
				return &http.Response{StatusCode: lookupStatus, Body: io.NopCloser(strings.NewReader(`{"data":[{"model_info":{"id":"deployment-fixture"},"litellm_params":{"model":"openai/google/gemma-4-26b-a4b"}}]}`))}, nil
			})}}
			answer, err := g.Chat(context.Background(), "vibe-research", nil)
			if err != nil || posts != 1 || gets != 1 || !strings.HasPrefix(answer.Text, "Original answer") {
				t.Fatal(answer, err, posts, gets)
			}
			want := "gateway-confirmed"
			if lookupStatus != 200 {
				want = "unverified"
			}
			if answer.Routing.Verification != want {
				t.Fatal(answer.Routing)
			}
			if lookupStatus == 200 && answer.Routing.Backend != "openai/google/gemma-4-26b-a4b" {
				t.Fatal(answer.Routing)
			}
		})
	}
}
