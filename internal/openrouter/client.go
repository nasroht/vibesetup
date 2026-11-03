package openrouter

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"strconv"
	"strings"
	"time"
)

// In Java terms:
// - http.Client is similar to java.net.http.HttpClient.
// - context.Context is similar to cancellation tokens / deadline propagation.
// - Go errors are explicit return values (val, err) rather than thrown exceptions.

const (
	DefaultBaseURL = "https://openrouter.ai/api/v1"
	DefaultTimeout = 30 * time.Second
)

// Client communicates with the OpenRouter Provisioning & Inference APIs.
type Client struct {
	managementKey string
	baseURL       string
	httpClient    *http.Client
}

// NewClient constructs an OpenRouter API client.
func NewClient(managementKey string, baseURL string, httpClient *http.Client) *Client {
	if baseURL == "" {
		baseURL = DefaultBaseURL
	}
	baseURL = strings.TrimRight(baseURL, "/")
	if httpClient == nil {
		httpClient = &http.Client{Timeout: DefaultTimeout}
	}
	return &Client{
		managementKey: managementKey,
		baseURL:       baseURL,
		httpClient:    httpClient,
	}
}

// CreateKeyRequest holds input parameters to provision a new OpenRouter key.
type CreateKeyRequest struct {
	Name        string     `json:"name"`
	Limit       *float64   `json:"limit,omitempty"`
	LimitReset  string     `json:"limit_reset,omitempty"`
	ExpiresAt   *time.Time `json:"-"` // Formatted as ISO 8601 UTC with seconds
	WorkspaceID string     `json:"workspace_id,omitempty"`
}

// CreateKeyResponse is returned when a new key is successfully generated.
type CreateKeyResponse struct {
	Key       string      `json:"key"` // Plaintext secret (only available once)
	Hash      string      `json:"hash"`
	Name      string      `json:"name"`
	Limit     *float64    `json:"limit,omitempty"`
	ExpiresAt *string     `json:"expires_at,omitempty"`
	Metadata  KeyMetadata `json:"metadata"`
}

type listKeysResponse struct {
	Data []KeyMetadata `json:"data"`
}

type singleKeyResponse struct {
	Data KeyMetadata `json:"data"`
}

type createResponseWrapper struct {
	Data struct {
		Key       string      `json:"key"`
		Hash      string      `json:"hash"`
		Name      string      `json:"name"`
		Limit     *float64    `json:"limit,omitempty"`
		ExpiresAt *string     `json:"expires_at,omitempty"`
	} `json:"data"`
	Key  string `json:"key"`
	Hash string `json:"hash"`
}

func (c *Client) newRequest(ctx context.Context, method, endpoint string, body any, authKey string) (*http.Request, error) {
	url := fmt.Sprintf("%s%s", c.baseURL, endpoint)
	var bodyReader io.Reader
	if body != nil {
		jsonBytes, err := json.Marshal(body)
		if err != nil {
			return nil, fmt.Errorf("failed to marshal request body: %w", err)
		}
		bodyReader = bytes.NewReader(jsonBytes)
	}

	req, err := http.NewRequestWithContext(ctx, method, url, bodyReader)
	if err != nil {
		return nil, fmt.Errorf("failed to create http request: %w", err)
	}

	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("User-Agent", "VibeSetup-GoRotator/1.0")

	bearerKey := authKey
	if bearerKey == "" {
		bearerKey = c.managementKey
	}
	if bearerKey != "" {
		req.Header.Set("Authorization", "Bearer "+bearerKey)
	}

	return req, nil
}

// ListKeys retrieves all provisioned keys for the account/workspace.
func (c *Client) ListKeys(ctx context.Context) ([]KeyMetadata, error) {
	req, err := c.newRequest(ctx, http.MethodGet, "/keys", nil, "")
	if err != nil {
		return nil, err
	}

	resp, err := c.httpClient.Do(req)
	if err != nil {
		return nil, fmt.Errorf("list keys network failure: %w", err)
	}
	defer resp.Body.Close()

	if resp.StatusCode != http.StatusOK {
		body, _ := io.ReadAll(resp.Body)
		return nil, fmt.Errorf("list keys error HTTP %d: %s", resp.StatusCode, string(body))
	}

	var res listKeysResponse
	if err := json.NewDecoder(resp.Body).Decode(&res); err != nil {
		return nil, fmt.Errorf("failed to decode list keys response: %w", err)
	}

	return res.Data, nil
}

// CreateKey generates a brand-new API key with an immutable expiration timestamp.
func (c *Client) CreateKey(ctx context.Context, input CreateKeyRequest) (*CreateKeyResponse, error) {
	payload := map[string]any{
		"name": input.Name,
	}
	if input.Limit != nil {
		payload["limit"] = *input.Limit
	}
	if input.LimitReset != "" {
		payload["limit_reset"] = input.LimitReset
	}
	if input.WorkspaceID != "" {
		payload["workspace_id"] = input.WorkspaceID
	}
	if input.ExpiresAt != nil {
		// OpenRouter requires UTC ISO 8601 with seconds: YYYY-MM-DDTHH:MM:SSZ
		payload["expires_at"] = input.ExpiresAt.UTC().Format("2006-01-02T15:04:05Z")
	}

	req, err := c.newRequest(ctx, http.MethodPost, "/keys", payload, "")
	if err != nil {
		return nil, err
	}

	resp, err := c.httpClient.Do(req)
	if err != nil {
		return nil, fmt.Errorf("create key network error: %w", err)
	}
	defer resp.Body.Close()

	bodyBytes, err := io.ReadAll(resp.Body)
	if err != nil {
		return nil, fmt.Errorf("failed to read create key response body: %w", err)
	}

	if resp.StatusCode != http.StatusOK && resp.StatusCode != http.StatusCreated {
		return nil, fmt.Errorf("create key failed with HTTP %d: %s", resp.StatusCode, string(bodyBytes))
	}

	var wrapper createResponseWrapper
	if err := json.Unmarshal(bodyBytes, &wrapper); err != nil {
		return nil, fmt.Errorf("failed to parse create key JSON: %w", err)
	}

	keySecret := wrapper.Data.Key
	hashID := wrapper.Data.Hash
	if keySecret == "" {
		keySecret = wrapper.Key
	}
	if hashID == "" {
		hashID = wrapper.Hash
	}

	return &CreateKeyResponse{
		Key:       keySecret,
		Hash:      hashID,
		Name:      wrapper.Data.Name,
		Limit:     wrapper.Data.Limit,
		ExpiresAt: wrapper.Data.ExpiresAt,
	}, nil
}

// DisableKey disables/deactivates an existing key without immediately deleting it.
func (c *Client) DisableKey(ctx context.Context, hash string) error {
	payload := map[string]any{"disabled": true}
	req, err := c.newRequest(ctx, http.MethodPatch, fmt.Sprintf("/keys/%s", hash), payload, "")
	if err != nil {
		return err
	}

	resp, err := c.httpClient.Do(req)
	if err != nil {
		return fmt.Errorf("disable key error: %w", err)
	}
	defer resp.Body.Close()

	if resp.StatusCode != http.StatusOK {
		body, _ := io.ReadAll(resp.Body)
		return fmt.Errorf("disable key failed with HTTP %d: %s", resp.StatusCode, string(body))
	}
	return nil
}

// DeleteKey permanently deletes an API key.
func (c *Client) DeleteKey(ctx context.Context, hash string) error {
	req, err := c.newRequest(ctx, http.MethodDelete, fmt.Sprintf("/keys/%s", hash), nil, "")
	if err != nil {
		return err
	}

	resp, err := c.httpClient.Do(req)
	if err != nil {
		return fmt.Errorf("delete key error: %w", err)
	}
	defer resp.Body.Close()

	if resp.StatusCode != http.StatusOK && resp.StatusCode != http.StatusNoContent {
		body, _ := io.ReadAll(resp.Body)
		return fmt.Errorf("delete key failed with HTTP %d: %s", resp.StatusCode, string(body))
	}
	return nil
}

// CheckInferenceKeyHealth verifies an inference key via GET /api/v1/key.
// This works with standard inference keys (does not require management key).
func (c *Client) CheckInferenceKeyHealth(ctx context.Context, inferenceKey string) (*KeyMetadata, error) {
	req, err := c.newRequest(ctx, http.MethodGet, "/key", nil, inferenceKey)
	if err != nil {
		return nil, err
	}

	resp, err := c.httpClient.Do(req)
	if err != nil {
		return nil, fmt.Errorf("inference key health check failed: %w", err)
	}
	defer resp.Body.Close()

	if resp.StatusCode != http.StatusOK {
		body, _ := io.ReadAll(resp.Body)
		return nil, fmt.Errorf("inference key returned HTTP %d: %s", resp.StatusCode, string(body))
	}

	var res singleKeyResponse
	if err := json.NewDecoder(resp.Body).Decode(&res); err != nil {
		return nil, fmt.Errorf("failed to decode key health response: %w", err)
	}
	return &res.Data, nil
}

// ErrorSignals inspects an HTTP response for key expiration or rate-limit indicators.
type ErrorSignals struct {
	IsExpired     bool
	IsRateLimited bool
	RetryAfter    time.Duration
	Message       string
}

// InspectErrorResponse examines HTTP status, response body, and headers for expiry or 429 signals.
func InspectErrorResponse(statusCode int, body []byte, headers http.Header) ErrorSignals {
	signals := ErrorSignals{}
	bodyLower := strings.ToLower(string(body))

	// Check 401 Unauthorized for expiration indicators
	if statusCode == http.StatusUnauthorized {
		if strings.Contains(bodyLower, "expired") || strings.Contains(bodyLower, "invalid api key") {
			signals.IsExpired = true
			signals.Message = "API key expired or invalid"
		}
	}

	// Check 429 Too Many Requests
	if statusCode == http.StatusTooManyRequests {
		signals.IsRateLimited = true
		signals.Message = "Rate limit exceeded"
		if retryHeader := headers.Get("Retry-After"); retryHeader != "" {
			if secs, err := strconv.Atoi(retryHeader); err == nil && secs > 0 {
				signals.RetryAfter = time.Duration(secs) * time.Second
			}
		}
	}

	return signals
}
