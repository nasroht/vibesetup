# ADR-0002: Modular Python Monorepo Architecture (src/vibesetup/)

## Status
Accepted & Implemented

## Context & Problem Statement
Prior to this architectural evolution, VibeSetup relied on unpackaged, standalone Python scripts residing in the root `scripts/` directory. While functional for isolated utility runs, this structure presented significant engineering trade-offs:

1. **Lack of Enforced Package Boundaries**: Inter-script dependencies relied on brittle `sys.path` manipulation, preventing clean imports and static typing across domains.
2. **Distribution & Invocation Ergonomics**: External orchestrators (Windows Task Scheduler targeting `C:\Scripts`, macOS LaunchAgents, and developer CLI shims) executed scripts via direct file paths without standard console script entry points or reproducible package installation.
3. **Domain Coupling**: Core operations (e.g., drift detection, state-machine workflow gates, model inference, worktree isolation) were loosely coupled without explicit interface contracts.

VibeSetup required a unified, strictly typed, standard Python monorepo structure located under `src/vibesetup/` using setuptools standard package layout. Crucially, this transition had to guarantee **100% backward compatibility** with legacy path-based invocations from Windows Task Scheduler, `C:\Scripts`, and macOS LaunchAgents while maintaining complete pass-through support for existing 137+ unit tests.

## Package Topology & Component Contracts
VibeSetup adopts a modular `src/`-layout containing 7 dedicated domain subpackages under `vibesetup`:

```
src/vibesetup/
├── tools/          # System utilities & CLI tools (sync, search, notify)
├── inference/      # Model routing & ask_model execution client
├── node_agent/     # Host verification, profile management & drift checking
├── work_executor/  # Isolated Git worktree lifecycle management
├── kandev/         # Workflow state machine & human review enforcement gate
├── media/          # Image admission controls & VRAM safety guards
└── operations/     # Repository checker & security perimeter verification
```

### 1. `vibesetup.tools`
- **Responsibility**: Houses operational tools for directory synchronization (`sync`), indexing and grep searching (`search`), and cross-platform notification dispatch (`notify`).
- **Contract**: Exposes stateless main entry functions (`main()`) that accept standard CLI arguments and return standardized exit codes (`0` for success, non-zero for error).

### 2. `vibesetup.inference`
- **Responsibility**: Provides the `ask_model` client interface and model alias resolution mechanism.
- **Contract**: Resolves logical model tier aliases (`fast`, `deep`, `research`, `flash`, `argon`) into concrete provider API endpoints and context window constraints. Guarantees structured responses and timeout safety boundaries.

### 3. `vibesetup.node_agent`
- **Responsibility**: Manages host configuration state and declarative node verification.
- **Contract**: Loads node profiles declaratively from `config/profiles/`, evaluates host system state against baseline profiles, and generates host drift reports (`vibesetup.node_agent.drift`).

### 4. `vibesetup.work_executor`
- **Responsibility**: Provides `WorktreeSandbox` for isolated task execution.
- **Contract**: Interacts with Git to spin up transient, clean worktrees off target branches, executes encapsulated workloads, and guarantees complete cleanup upon execution teardown or failure handling.

### 5. `vibesetup.kandev`
- **Responsibility**: Governs task progression via the `KandevReviewGate` finite state machine.
- **Contract**: Strictly enforces state transition invariants:
  $$\text{Backlog} \longrightarrow \text{Ready} \longrightarrow \text{Running} \longrightarrow \text{Review} \longrightarrow \text{Done}$$
  Direct promotion to `Done` is strictly blocked unless a valid human approval token is presented during the `Review` phase.

### 6. `vibesetup.media`
- **Responsibility**: Provides media processing guardrails via `image_admission` and VRAM safety checking.
- **Contract**: Inspects input image dimensions and formats before model submission; verifies local hardware VRAM availability to prevent GPU OOM conditions.

### 7. `vibesetup.operations`
- **Responsibility**: Performs automated repository integrity checking and security perimeter audits.
- **Contract**: Verifies key file structures, inspects security boundary configurations, and ensures environment secrets are not committed or exposed.

## Delegation Bridge Pattern
To achieve seamless backward compatibility without maintaining duplicate business logic, VibeSetup employs a **Delegation Bridge Pattern**. 

1. **Package Canonicality**: All functional implementations, algorithms, and state management logic reside strictly within `src/vibesetup/<subpackage>/`.
2. **Script Shims**: Legacy scripts in `scripts/` (and external wrappers at `C:\Scripts` or macOS LaunchAgent paths) act as thin, delegation bridges.
3. **Seamless Execution**: Script shims import the corresponding canonical module from `vibesetup.*` and delegate invocation to module `main()` routines or class interfaces.
4. **Test Suite Preservation**: Existing unit tests targeting `scripts/` or direct imports continue operating unchanged, while new tests target `vibesetup.*` domain packages directly.

```
+------------------------------------+       Delegates To       +-----------------------------------------+
| Legacy Invocation                  | -----------------------> | Canonical Monorepo Package              |
| - scripts/sync.py                  |                          | - src/vibesetup/tools/sync.py           |
| - C:\Scripts\sync.py               |                          | - src/vibesetup/kandev/review_gate.py   |
| - macOS LaunchAgents               |                          | - src/vibesetup/work_executor/sandbox.py|
+------------------------------------+                          +-----------------------------------------+
```

## Console Script Entry Points
Distribution via standard Python packaging (`pyproject.toml`) registers executable console scripts mapping directly to subpackage modules:

```toml
[project.scripts]
vibe-sync = "vibesetup.tools.sync:main"
vibe-search = "vibesetup.tools.search:main"
vibe-notify = "vibesetup.tools.notify:main"
vibe-ask = "vibesetup.inference.ask:main"
vibe-drift = "vibesetup.node_agent.drift:main"
```

Invoking these binaries directly from any shell environment triggers the underlying modular subpackage without needing direct script paths or environment manipulations.

## Verification & Acceptance Criteria
- **Package Installation**: `pip install -e .` cleanly registers `vibesetup` package from `src/` and exposes all 5 `vibe-*` console scripts.
- **Console Script Execution**: `vibe-sync`, `vibe-search`, `vibe-notify`, `vibe-ask`, and `vibe-drift` execute correctly via system CLI.
- **Backward Compatibility**: Existing task invocations via `scripts/` and legacy pathways execute without breaking changes.
- **State Machine Enforcement**: `KandevReviewGate` rejects state transitions to `Done` when human review approval tokens are absent.
- **Worktree Isolation**: `WorktreeSandbox` creates clean isolated Git worktrees and guarantees context teardown on completion or error.
- **Test Suite Coverage**: All 137+ existing unit tests pass cleanly alongside new package-level unit and integration tests.
