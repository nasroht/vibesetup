package openrouter

import (
	"fmt"
	"os"
	"path/filepath"
	"regexp"
	"strings"

	"gopkg.in/yaml.v3"
)

// In Java terms:
// - os.ReadFile / os.WriteFile are like java.nio.file.Files.readString / writeString.
// - yaml.v3 is like SnakeYAML or Jackson-dataformat-yaml.

// SyncOptions configures synchronization of rotated keys across local configuration targets.
type SyncOptions struct {
	EnvPath       string
	LiteLLMPath   string
	PrimaryModel  string // e.g. "cloud-openrouter"
}

// SyncEnvFile updates or appends key variables in the target .env file.
func SyncEnvFile(envPath string, primaryKey, secondaryKey string) error {
	if envPath == "" {
		return nil
	}

	dir := filepath.Dir(envPath)
	if dir != "" && dir != "." {
		if err := os.MkdirAll(dir, 0755); err != nil {
			return fmt.Errorf("failed to create env dir: %w", err)
		}
	}

	content := ""
	if existing, err := os.ReadFile(envPath); err == nil {
		content = string(existing)
	}

	updates := map[string]string{
		"OPENROUTER_API_KEY":           primaryKey,
		"OPENROUTER_API_KEY_PRIMARY":   primaryKey,
		"OPENROUTER_API_KEY_SECONDARY": secondaryKey,
	}

	for varName, val := range updates {
		if val == "" {
			continue
		}
		pattern := regexp.MustCompile(fmt.Sprintf(`(?m)^(\s*%s\s*=).*$`, regexp.QuoteMeta(varName)))
		if pattern.MatchString(content) {
			content = pattern.ReplaceAllString(content, fmt.Sprintf("${1}%s", val))
		} else {
			content = strings.TrimRight(content, "\r\n") + fmt.Sprintf("\n%s=%s\n", varName, val)
		}
	}

	return os.WriteFile(envPath, []byte(content), 0600)
}

// SyncLiteLLMConfig updates or injects pooled OpenRouter keys into litellm-config.yaml.
func SyncLiteLLMConfig(configPath string, primaryKey, secondaryKey string) error {
	if configPath == "" {
		return nil
	}

	data, err := os.ReadFile(configPath)
	if err != nil {
		if os.IsNotExist(err) {
			return nil // config file not present yet
		}
		return fmt.Errorf("failed to read litellm config: %w", err)
	}

	var root yaml.Node
	if err := yaml.Unmarshal(data, &root); err != nil {
		return fmt.Errorf("failed to parse yaml config: %w", err)
	}

	// We safely search and update existing OpenRouter model entries in model_list
	// Look for model_list -> sequence of models -> litellm_params -> api_key
	updated := false
	if len(root.Content) > 0 && root.Content[0].Kind == yaml.MappingNode {
		topMap := root.Content[0]
		for i := 0; i < len(topMap.Content); i += 2 {
			keyNode := topMap.Content[i]
			valNode := topMap.Content[i+1]

			if keyNode.Value == "model_list" && valNode.Kind == yaml.SequenceNode {
				for _, modelItem := range valNode.Content {
					if modelItem.Kind != yaml.MappingNode {
						continue
					}
					isOpenRouter := false
					var paramsNode *yaml.Node

					for j := 0; j < len(modelItem.Content); j += 2 {
						k := modelItem.Content[j]
						v := modelItem.Content[j+1]
						if k.Value == "model_name" && strings.Contains(strings.ToLower(v.Value), "openrouter") {
							isOpenRouter = true
						}
						if k.Value == "litellm_params" && v.Kind == yaml.MappingNode {
							paramsNode = v
						}
					}

					if isOpenRouter && paramsNode != nil {
						for p := 0; p < len(paramsNode.Content); p += 2 {
							pk := paramsNode.Content[p]
							pv := paramsNode.Content[p+1]
							if pk.Value == "api_key" {
								// If referencing env var, ensure it uses OPENROUTER_API_KEY
								if !strings.HasPrefix(pv.Value, "os.environ/") {
									pv.Value = primaryKey
									updated = true
								}
							}
						}
					}
				}
			}
		}
	}

	if updated {
		outBytes, err := yaml.Marshal(&root)
		if err != nil {
			return fmt.Errorf("failed to marshal updated litellm config: %w", err)
		}
		return os.WriteFile(configPath, outBytes, 0644)
	}

	return nil
}
