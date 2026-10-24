# Agent Routing & Execution Rules

## Aggressive Local-First Mandate
* **Zero Marginal Cost & Low Latency:** 100% of routine development, code generation, refactoring, tests, and commit messages MUST execute on local sovereign models (`vibe-fast` or `vibe-deep`).
* **Cloud Quarantine:** Cloud models (`cloud-gemini-flash`, `cloud-gemini-argon`) are strictly quarantined as emergency parachutes. Cloud models are **forbidden** for routine turns and allowed ONLY when:
  1. The prompt context exceeds the 48k local window (LiteLLM handles this automatically via `context_window_fallbacks`).
  2. `vibe-deep` fails the same compiler/test verification check twice consecutively (escalate for 1 turn to unblock, then return to local immediately).
  3. High-level mobile voice brainstorming on iOS before locking the blueprint in `plan.md`.

## Model Selection Strategy (Benchmark-Tuned)
* **Use `vibe-fast` (`mac-llm:4000/v1` or local `miniwin:1234/v1`) for:**
  * Sub-second reactive tasks (1.01s TTFT on RTX 5080)
  * Autocomplete, inline edits, single-function modifications
  * Variable, method, and symbol renaming refactors
  * Git commit messages and PR descriptions
  * Quick Lua table adjustments or simple UI tweaks
* **Use `vibe-deep` (`mac-llm:4000/v1`) for:**
  * High-throughput whole-file generation (44.7 tokens/sec sustained on M2 Pro MLX)
  * Executing sequential milestones from `plan.md`
  * Large multi-file Go concurrency, interface design, and worker pools
  * Deep context tasks utilizing the full 48k context window (49,152 tokens)
  * Ruby on Rails model associations, controllers, and migrations
  * SwiftUI view hierarchies and `@Observable` state architecture

## Execution Loop for `plan.md`
* Read `plan.md` before modifying any files and execute only one milestone at a time.
* Never modify files outside the scope of the active milestone.
* Immediately after editing any file, run the corresponding language verification command below.
* If the verification command fails, feed the compiler or linter output back into `vibe-deep` and fix the error before moving to the next milestone.
* **Escalation Rule:** If `vibe-deep` fails the same verification check twice in a row, switch the model to `cloud-gemini-flash` (or `cloud-gemini-argon`) for exactly one turn to resolve the blocker, then return to `vibe-deep`.

## Cross-Device Remote Execution
* **From Windows to Mac:** Execute commands, inspect logs, or manage services on the MacBook Pro gateway (`mac-llm`) remotely via:
  ```powershell
  ssh mac "<command>"
  ```
* **From Mac to Windows:** Execute commands or inspect GPU status on the Windows RTX 5080 speed node (`miniwin`) remotely via:
  ```bash
  ssh miniwin "<command>"
  # or
  ssh win "<command>"
  ```

## Language Verification Commands & Standards

### Go Applications
* **Format & Verify:** Run `gofmt -s -w . && go vet ./... && go test ./...` after every milestone.
* **Standards:** Prefer explicit error handling, table driven tests, and standard library packages where possible. Avoid unnecessary third party dependencies.

### World of Warcraft Lua Addons
* **Format & Verify:** Run `luacheck .` after every edit to catch unintended global variables and syntax errors.
* **Standards:** Keep addon state inside a local addon namespace table passed via `local addonName, addon = ...`. Never pollute `_G` unless explicitly required for XML frames or slash commands. Reference `API_CONTEXT.md` if present.

### Ruby on Rails
* **Format & Verify:** Run `bundle exec rubocop -A <modified_file>` and `bundle exec rails test <test_file>` after every edit.
* **Standards:** Keep controllers skinny and push business logic into service objects or models. Always inspect `db/schema.rb` before writing queries or migrations.

### Swift & Native iOS (SwiftUI)
* **Format & Verify:** Run `swiftlint --fix && swiftlint` and verify builds via `xcodebuild -scheme <AppScheme> -destination 'platform=iOS Simulator,name=iPhone 16 Pro' build`.
* **Standards:** Strictly target Swift 6 and modern SwiftUI. Use `@Observable` instead of `ObservableObject`, `@State` instead of `@StateObject`, and `NavigationStack` instead of `NavigationView`.

## Security & Secret Management (All Repositories)
* **Zero Hardcoded Secrets:** Never hardcode API keys, tokens, credentials, or private keys in source code, unit tests, scripts, or documentation. Use dummy placeholders in tests.
* **Standard Secret Loading:** Always read secrets at runtime from environment variables (`os.Getenv` in Go, `ENV` in Rails), OS Keychain, or untracked XDG user config files (`~/.config/<app>/`).
* **New & Existing Repo Scaffolding:** When creating a new repository or adding configuration to an existing one, commit only a safe `.env.example` (or `config.example.toml`) with empty placeholders, ensure `.env*` and secret files are listed in `.gitignore`, and rely on the machine-wide `gitleaks` pre-commit/pre-push hooks (`~/.config/git/hooks`) to verify zero leaks before committing.
