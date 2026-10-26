# Agent Rules & Coding Standards

## Model Selection Guidelines (For Tools with Model Selection: OpenCode, Continue, CLI)
* **`vibe-fast` (`mac-llm:4000/v1` or local `miniwin:1234/v1`):**
  * Sub-second reactive tasks (1.01s TTFT on RTX 5080)
  * Autocomplete, inline edits, single-function modifications
  * Variable, method, and symbol renaming refactors
  * Git commit messages and PR descriptions
  * Quick Lua table adjustments or simple UI tweaks
* **`vibe-deep` (`mac-llm:4000/v1`):**
  * High-throughput whole-file generation (44.7 tokens/sec sustained on M2 Pro MLX)
  * Executing sequential milestones from `plan.md`
  * Large multi-file Go concurrency, interface design, and worker pools
  * Deep context tasks utilizing the full 32k context window (32,768 tokens)
  * Ruby on Rails model associations, controllers, and migrations
  * SwiftUI view hierarchies and `@Observable` state architecture

## Windows Terminal & Modern Shell Standard (Mandatory)
* **Never Default to Legacy `powershell.exe`:** Do not recommend, spawn, or default to legacy Windows PowerShell 5.1 (`powershell.exe`) or legacy console windows (`conhost.exe`).
* **Windows Terminal (`wt`) 100% of the Time:**
  * For all interactive terminal work, user guidance, or launching new terminal windows, always use **Windows Terminal (`wt.exe` or `wt`)**.
  * Modern PowerShell 7 (`pwsh.exe` / `pwsh`) is the mandatory default shell across Windows.
* **Scripts, Shims, and Tooling:**
  * All generated shims, CLI wrappers, and automated tasks on Windows must target `pwsh.exe` (e.g., `@pwsh.exe -NoProfile -ExecutionPolicy Bypass ...`).
  * When spawning interactive sessions or long-running commands for the user, launch them inside Windows Terminal:
    ```cmd
    wt -d "<directory>" pwsh -NoProfile ...
    ```

## Cross-Device Remote Execution
* **From Windows to Mac:** Execute commands, inspect logs, or manage services on the MacBook Pro gateway (`mac-llm`) remotely via:
  ```pwsh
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
