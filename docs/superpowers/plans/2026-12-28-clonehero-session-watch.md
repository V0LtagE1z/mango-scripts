# Clone Hero session monitor Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add a persistent Mango script and user service that activates GameMode and blocks system sleep while Clone Hero runs, without modifying the game installation.

**Architecture:** A testable Bash monitor matches the resolved executable path under `/proc`, checks GameMode before issuing its toggle request, and holds `systemd-inhibit` around the session loop. The repository installer migrates the previously hand-installed service with backups.

**Tech Stack:** Bash, procfs, procps-ng (`pgrep`), coreutils (`readlink`), GameMode CLI, systemd user services, shell test harness.

**Spec:** `docs/superpowers/specs/2026-12-28-clonehero-session-watch-design.md`

## Global Constraints

- Never modify files under the Clone Hero installation directory.
- Default executable: `$HOME/Games/Clone Hero/clonehero`; allow `CLONEHERO_GAME_EXE` override.
- Treat `gamemoded --request=PID` as a toggle; query `gamemoded --status=PID` first.
- Keep sleep inhibition active while any matching game PID exists, including PID transitions.
- Preserve existing GameMode hooks, idle-manager behavior, and Steam launch instructions.
- Back up pre-existing files before installer replacement or legacy migration.
- Do not require root for installation or runtime.

## Review Focus

- Same process name but a different executable path must not trigger monitoring.
- Unity PID replacement must not release the inhibitor between processes.
- A PID already registered with GameMode must not receive a second toggle request.
- Failed GameMode registration must be retried while inhibition remains active.
- Closing the final game process must release the inhibitor and return to idle watching.

---

### Task 1: Testable Clone Hero session monitor

**Files:**
- Create: `bin/mango-clonehero-session-watch`
- Create: `tests/test-mango-clonehero-session-watch.sh`

**Interfaces:**
- Consumes procfs executable links, `pgrep -x clonehero`, `gamemoded --status=PID`, `gamemoded --request=PID`, and `systemd-inhibit`.
- Produces `watch` (default), `--hold`, and `--once` modes, with environment overrides for paths, command binaries, and polling/grace intervals.

- [x] Write tests for exact path matching, registration only when needed, PID transition under one inhibitor, retry after request failure, and no-game `--once`.
- [x] Run tests and confirm they fail because the monitor is absent.
- [x] Implement the monitor with discovery, registration, session-hold, and outer-watch functions.
- [x] Run the tests and confirm all pass; run `bash -n` on the script and tests.

### Task 2: User service and installer migration

**Files:**
- Create: `systemd/user/mango-clonehero-session-watch.service`
- Modify: `install.sh`

**Interfaces:**
- Consumes `bin/mango-clonehero-session-watch`.
- Produces enabled `mango-clonehero-session-watch.service` and safe migration from `clonehero-session-watch.service`.

- [x] Add the user service.
- [x] Extend `install.sh` to stop/disable the legacy unit, back up and remove its old unit/script, install the new files, reload systemd, and enable the new service.
- [x] Run `sh -n install.sh` and verify the unit with `systemd-analyze verify` when its executable path can be resolved.
- [x] Review backup and migration ordering to ensure the old watcher is stopped before the new service starts and no unrelated files are removed.

### Task 3: Documentation and repository validation

**Files:**
- Modify: `README.md`

**Interfaces:**
- Consumes the final monitor, unit, and installer behavior.
- Produces complete documentation of behavior, dependencies, configuration, installation, migration, diagnostics, validation, and uninstall.

- [x] Update repository tree and behavior sections, distinguishing Clone Hero Launcher integration from Steam launch options.
- [x] Update dependencies, machine-specific paths, installation, diagnostics, validation, and uninstall instructions.
- [x] Run shell syntax checks, the monitor test harness, Python bytecode validation, and unit verification where available.
- [x] Review README commands and filenames against the actual repository tree.

## Verification record

- `bash -n` passed for the new monitor, test harness, and installer; `sh -n install.sh` passed.
- `bash tests/test-mango-clonehero-session-watch.sh` passed all simulated process, GameMode, PID-transition, retry, and session-release cases.
- `python -m py_compile bin/mango-gamepad-activity.py` passed.
- An isolated installer migration simulation passed: legacy service/script were backed up and removed, repository-managed files were installed, and the new service was enabled.
- `systemd-analyze verify systemd/user/mango-clonehero-session-watch.service` passed with the referenced executable temporarily installed at the expected user path.
- `systemd-analyze --user verify` could not be run in the isolated build environment because its user systemd runtime socket is unavailable; the unit file itself passed static verification.
