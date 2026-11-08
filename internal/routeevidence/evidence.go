// Package routeevidence collects routing metadata; it never generates completions.
package routeevidence

import (
	"context"
	"encoding/json"
	"io"
	"net/http"
	"net/url"
	"strconv"
	"strings"
	"time"
)

type Input struct {
	RequestedModel string            `json:"requested_model"`
	ResponseModel  string            `json:"response_model"`
	ResponseID     string            `json:"response_id"`
	Headers        map[string]string `json:"headers"`
}

// Evidence separates gateway attribution from upstream provider confirmation.
// Missing retry/fallback counts remain null, never an invented zero.
type Evidence struct {
	Verification     string   `json:"verification"`
	Backend          string   `json:"backend"`
	CallID           string   `json:"call_id,omitempty"`
	DeploymentID     string   `json:"deployment_id,omitempty"`
	ResponseID       string   `json:"response_id,omitempty"`
	APIBase          string   `json:"api_base,omitempty"`
	Retries          *int     `json:"retries"`
	Fallbacks        *int     `json:"fallbacks"`
	GatewayCost      *float64 `json:"gateway_reported_cost,omitempty"`
	Provider         string   `json:"provider,omitempty"`
	ProviderCost     *float64 `json:"provider_reported_cost,omitempty"`
	ConfiguredEffort string   `json:"configured_reasoning_effort,omitempty"`
	Reason           string   `json:"reason,omitempty"`
}

type Collector struct {
	GatewayURL    string
	GatewayKey    string
	OpenRouterKey string
	HTTP          *http.Client
}

// FromResponse copies only routing headers; provider cookies and auth are excluded.
func FromResponse(requested, model, id string, headers http.Header) Input {
	in := Input{RequestedModel: requested, ResponseModel: model, ResponseID: id,
		Headers: make(map[string]string)}
	for _, name := range []string{"x-litellm-call-id", "x-litellm-model-id", "x-litellm-model-api-base",
		"x-litellm-attempted-retries", "x-litellm-attempted-fallbacks", "x-litellm-response-cost"} {
		in.Headers[name] = headers.Get(name)
	}
	return in
}

func count(value string) *int {
	n, err := strconv.Atoi(value)
	if err != nil || n < 0 {
		return nil
	}
	return &n
}

func cost(value string) *float64 {
	n, err := strconv.ParseFloat(value, 64)
	if err != nil || n < 0 || n != n || n > 1e9 {
		return nil
	}
	return &n
}

// Text rejects control characters and URL/credential-shaped identifiers.
// Raw headers, model configuration and error bodies are never returned.
func Text(s string) string {
	if len(s) > 256 || strings.ContainsAny(s, "\r\n\t?=@&\\") || strings.Contains(s, "://") {
		return ""
	}
	for _, prefix := range []string{"sk-", "Bearer ", "os.environ/"} {
		if strings.Contains(s, prefix) {
			return ""
		}
	}
	return s
}

func apiBase(raw string) string {
	u, err := url.Parse(raw)
	if err != nil || (u.Scheme != "http" && u.Scheme != "https") || u.Host == "" || u.User != nil {
		return ""
	}
	// Only origin is needed for attribution; paths and query strings may contain secrets.
	return u.Scheme + "://" + u.Host
}

// Observe is entirely offline and does not treat an alias or finish reason as proof.
func Observe(in Input) Evidence {
	h := make(map[string]string)
	for k, v := range in.Headers {
		h[strings.ToLower(k)] = v
	}
	return Evidence{
		Verification: "unverified", Backend: "unverified",
		CallID:       Text(h["x-litellm-call-id"]),
		DeploymentID: Text(h["x-litellm-model-id"]),
		ResponseID:   Text(in.ResponseID),
		APIBase:      apiBase(h["x-litellm-model-api-base"]),
		Retries:      count(h["x-litellm-attempted-retries"]),
		Fallbacks:    count(h["x-litellm-attempted-fallbacks"]),
		GatewayCost:  cost(h["x-litellm-response-cost"]),
		Reason:       "deployment_evidence_missing",
	}
}

func (c Collector) get(ctx context.Context, endpoint, key string, dst any) bool {
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, endpoint, nil)
	if err != nil {
		return false
	}
	req.Header.Set("Authorization", "Bearer "+key)
	client := c.HTTP
	if client == nil {
		client = &http.Client{Timeout: 3 * time.Second}
	}
	// Reject redirects, including same-origin redirects, so credentials cannot be forwarded.
	copyClient := *client
	copyClient.CheckRedirect = func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse }
	resp, err := copyClient.Do(req)
	if err != nil {
		return false
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return false
	}
	return json.NewDecoder(io.LimitReader(resp.Body, 2<<20)).Decode(dst) == nil
}

// Collect performs at most one authenticated gateway metadata GET and one
// OpenRouter generation GET. It never retries, calls inference, or follows a
// URL supplied by model output/response headers.
func (c Collector) Collect(ctx context.Context, in Input) Evidence {
	e := Observe(in)
	if e.CallID == "" || e.DeploymentID == "" || c.GatewayKey == "" {
		return e
	}
	base, err := url.Parse(strings.TrimRight(c.GatewayURL, "/"))
	if err != nil || base.User != nil || base.Host == "" ||
		(base.Scheme != "http" && base.Scheme != "https") || base.RawQuery != "" || base.Fragment != "" {
		e.Reason = "gateway_url_invalid"
		return e
	}
	base.Path += "/model/info"
	q := url.Values{"litellm_model_id": []string{e.DeploymentID}}
	base.RawQuery = q.Encode()
	var info struct {
		Data []struct {
			Params struct {
				Model  string `json:"model"`
				Effort string `json:"reasoning_effort"`
			} `json:"litellm_params"`
			Info struct {
				ID string `json:"id"`
			} `json:"model_info"`
		} `json:"data"`
	}
	if !c.get(ctx, base.String(), c.GatewayKey, &info) {
		e.Reason = "deployment_lookup_unavailable"
		return e
	}
	matches := 0
	upstream := ""
	effort := ""
	for _, row := range info.Data {
		if row.Info.ID == e.DeploymentID {
			matches++
			upstream = Text(row.Params.Model)
			effort = Text(row.Params.Effort)
		}
	}
	if matches != 1 || upstream == "" {
		e.Reason = "deployment_match_missing_or_ambiguous"
		return e
	}
	e.Verification, e.Backend, e.Reason = "gateway-confirmed", upstream, ""
	e.ConfiguredEffort = effort
	if !strings.HasPrefix(upstream, "openrouter/") {
		return e
	}
	if c.OpenRouterKey == "" {
		e.Reason = "provider_lookup_credentials_unavailable"
		return e
	}
	if !strings.HasPrefix(e.ResponseID, "gen-") {
		e.Reason = "provider_generation_id_unavailable"
		return e
	}
	// The destination is fixed; never send a provider key to a gateway-supplied URL.
	endpoint := "https://openrouter.ai/api/v1/generation?" + url.Values{"id": []string{e.ResponseID}}.Encode()
	var generation struct {
		Data struct {
			ID       string   `json:"id"`
			Model    string   `json:"model"`
			Provider string   `json:"provider_name"`
			Cost     *float64 `json:"total_cost"`
		} `json:"data"`
	}
	if !c.get(ctx, endpoint, c.OpenRouterKey, &generation) {
		e.Reason = "provider_lookup_unavailable"
		return e
	}
	g := generation.Data
	if g.ID != e.ResponseID || g.Model != strings.TrimPrefix(upstream, "openrouter/") || Text(g.Provider) == "" {
		e.Reason = "provider_record_mismatch"
		return e
	}
	e.Verification, e.Provider = "provider-confirmed", Text(g.Provider)
	if g.Cost != nil {
		e.ProviderCost = cost(strconv.FormatFloat(*g.Cost, 'g', -1, 64))
	}
	return e
}
