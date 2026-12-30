package familyhub

import (
	"crypto/subtle"
	"net/http"
	"strings"
)

// RequireBearer wraps next with constant-time Bearer token validation.
func RequireBearer(expectedToken string, next http.Handler) http.Handler {
	expected := []byte(strings.TrimSpace(expectedToken))
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if len(expected) == 0 {
			writeJSONError(w, http.StatusServiceUnavailable, "Family hub token not configured.")
			return
		}
		auth := r.Header.Get("Authorization")
		if !strings.HasPrefix(auth, "Bearer ") {
			writeJSONError(w, http.StatusUnauthorized, "Missing bearer token.")
			return
		}
		provided := []byte(strings.TrimSpace(strings.TrimPrefix(auth, "Bearer ")))
		if len(provided) != len(expected) || subtle.ConstantTimeCompare(provided, expected) != 1 {
			writeJSONError(w, http.StatusUnauthorized, "Invalid bearer token.")
			return
		}
		next.ServeHTTP(w, r)
	})
}
