package research

import (
	"os"
	"path/filepath"
	"testing"

	"gopkg.in/yaml.v3"
)

func TestGatewayAndClientYAMLParse(t *testing.T) {
	for _, name := range []string{"config/gateway/litellm-config-miniwin.yaml", "templates/configs/litellm-config.yaml", "templates/configs/continue-config.yaml", "templates/configs/aichat-config.yaml", "templates/configs/mods.yml", "config/profiles/mac-llm.yaml"} {
		t.Run(name, func(t *testing.T) {
			data, err := os.ReadFile(filepath.Join("..", "..", filepath.FromSlash(name)))
			if err != nil {
				t.Fatal(err)
			}
			var config map[string]any
			if err = yaml.Unmarshal(data, &config); err != nil {
				t.Fatal(err)
			}
		})
	}
}

func TestSubscriptionReasoningIsCompatibleWithBothAPIs(t *testing.T) {
	data, err := os.ReadFile(filepath.Join("..", "..", "config", "gateway", "litellm-config-miniwin.yaml"))
	if err != nil {
		t.Fatal(err)
	}
	var config struct {
		Models []struct {
			Name   string         `yaml:"model_name"`
			Params map[string]any `yaml:"litellm_params"`
		} `yaml:"model_list"`
	}
	if err = yaml.Unmarshal(data, &config); err != nil {
		t.Fatal(err)
	}
	for alias, effort := range map[string]string{"gpt-sol-developer": "medium", "gpt-sol-architect": "high", "gpt-astra-specialist": "medium"} {
		found := false
		for _, model := range config.Models {
			if model.Name != alias {
				continue
			}
			found = true
			if model.Params["reasoning_effort"] != effort {
				t.Fatalf("%s reasoning must use the supported top-level parameter", alias)
			}
			if extra, ok := model.Params["extra_body"].(map[string]any); ok && extra["reasoning_effort"] != nil {
				t.Fatalf("%s leaks an unsupported Responses parameter", alias)
			}
		}
		if !found {
			t.Fatal("missing alias", alias)
		}
	}
}
