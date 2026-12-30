package research

import (
	"os"
	"path/filepath"
	"strings"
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

func TestMiniwinGatewayIsLocalOnlyWithGemma4Research(t *testing.T) {
	raw, err := os.ReadFile(filepath.Join("..", "..", "config", "gateway", "litellm-config-miniwin.yaml"))
	if err != nil {
		t.Fatal(err)
	}
	text := string(raw)
	for _, forbidden := range []string{"openrouter/", "OPENROUTER_API_KEY", "chatgpt/"} {
		if strings.Contains(text, forbidden) {
			t.Fatalf("gateway config must not contain retired provider %q", forbidden)
		}
	}
	var config struct {
		Models []struct {
			Name   string         `yaml:"model_name"`
			Params map[string]any `yaml:"litellm_params"`
		} `yaml:"model_list"`
	}
	if err = yaml.Unmarshal(raw, &config); err != nil {
		t.Fatal(err)
	}
	want := map[string]string{
		"vibe-local":    "openai/gpt-oss-20b",
		"vibe-fast":     "openai/gpt-oss-20b",
		"vibe-research": "openai/unsloth/gemma-4-26b-a4b-it",
		"vibe-embed":    "openai/text-embedding-nomic-embed-text-v1.5",
	}
	got := map[string]string{}
	var researchExtraBody map[string]any
	for _, model := range config.Models {
		m, _ := model.Params["model"].(string)
		got[model.Name] = m
		if model.Name == "vibe-research" {
			researchExtraBody, _ = model.Params["extra_body"].(map[string]any)
		}
	}
	for alias, target := range want {
		if got[alias] != target {
			t.Fatalf("%s: got %q, want %q", alias, got[alias], target)
		}
	}
	if effort, _ := researchExtraBody["reasoning_effort"].(string); effort != "none" {
		t.Fatalf("vibe-research extra_body.reasoning_effort: got %q, want %q", effort, "none")
	}
}
