# Architecture

How omarchy-macos is built. Behavior is defined in [SPEC.md](../SPEC.md); this
document explains where that behavior lives. Requirement IDs such as `PLC-5`
refer to the spec.

## One generator, many outputs

`install.sh` is the single source for everything installed. It writes the
AeroSpace, skhd and SketchyBar configuration, shell and Perl helpers, Swift
helper sources (compiled at install time), LaunchAgents and the desktop widget.
`omarchy.sh` is the stable command entry point and delegates to it (INS-1).

Generated files are outputs. Change the generator, test it, then deploy with
`./omarchy.sh refresh` (INS-3). Editing a file under `~/.config` only lasts
until the next refresh.

## Components

| Component | Owns | Spec |
|---|---|---|
| AeroSpace | Tiling, focus, workspaces, window-detected callbacks, binding modes | WS, PLC, LAY |
| skhd | User-facing global chords (side-specific left Option), app launchers, Native Input toggle | KEY |
| SketchyBar | Per-monitor workspace bar, front app, status alerts | BAR |
| Control-arrow helper (Swift app) | Tail-position event tap for word navigation, canary-gated | TXT |
| Window-state helper (`window_state.pl`, system Perl + `JSON::PP`) | Save, match, restore, ownership repair | SAV, RST, APP |
| Placement helper (`new_window_placement.sh`) | The single new-window decision | PLC |
| Window-state saver (LaunchAgent) | Periodic and shutdown saves, startup pending guard, log rotation | SAV-2, SAV-4, DIAG-1 |
| Shortcut widget (Swift app) | Desktop cheat sheet and PNG | INS-6 |
| JankyBorders (optional) | Focused-window border | BAR-8 |

### Key flows

**New window** (PLC): AeroSpace detects a window → the catch-all callback runs
`window_state_debounced_save.sh window-detected` and `new_window_placement.sh
<id>` → placement takes the lock, applies the PLC rules in order, issues at
most one `move-node-to-workspace` (with `--focus-follows-window` only for a
launch), requests a debounced save and runs `responsive_layout.sh` for the
final workspace. For an assigned app, the target is the window's explicit
placement record, else its assigned workspace (APP-5, APP-6).

**Login** (SAV-4, RST): the saver starts and writes the pending startup guard →
AeroSpace starts and runs `startup_restore.sh` → restore takes over the guard,
repairs workspaces, replays the snapshot with bounded retries, applies
ownership, and either clears the guard or sets the incomplete marker with a
grace-period worker.

**Monitor change** (RST-8, SAV-3): SketchyBar display or wake event →
`display_reload.sh` starts `topology_restore.sh` → waits for the topology to
settle → moves windows off detached slots, replays that topology's snapshot,
applies ownership, pins workspaces, without taking focus → saves. Until then automatic
saves are skipped, and each skipped save starts the same replay.

**Workspace switch** (WS): skhd → `goto_space.sh <key> [--move|--move-follow]`
→ resolves the monitor under the mouse → focuses the monitor, pins the
workspace, activates it → `workspace_change_log.sh` records the transition
(DIAG-3). The move variants, and `move_node_to_monitor_and_save.sh`, also
record the moved window's new workspace as its explicit placement (APP-6).

## Files

### Repository

| Path | Purpose |
|---|---|
| `SPEC.md` | Behavioral contract |
| `install.sh` | Generator and command implementation |
| `omarchy.sh` | Entry point |
| `tests/*_fake.sh` | Fake tests: extract generated scripts and run them against fake binaries and state |
| `scripts/check_spec_drift.sh` | Fails when behavior-like diffs lack a `SPEC.md` change |
| `scripts/install-cua-driver-local.sh` | Optional, unrelated CuaDriver installer (see README) |
| `README.md`, `SHORTCUTS.md` | User guide and key map |
| `docs/` | Development guide, this file, proposals, history |

### Generated on the machine

| Path | Contents |
|---|---|
| `~/.aerospace.toml` | AeroSpace config: gaps, normalization, bindings, callbacks, monitor assignments |
| `~/.config/aerospace/` | Helpers (`goto_space.sh`, `new_window_placement.sh`, `startup_restore.sh`, `topology_restore.sh`, `window_state.pl`/`.sh`, saver, repair, responsive layout, Native Input, diagnostics), Swift sources and compiled helpers (`monitor_frame`, `window_onscreen`, `window_picker`, `shortcut_image`), and the saved state `omarchy_window_state.json` |
| `~/.config/skhd/skhdrc` | Global chords |
| `~/.config/sketchybar/` | `sketchybarrc`, `colors.sh`, `items/`, `plugins/`, `space_aliases` |
| `~/.config/borders/` | Only with `OMARCHY_ENABLE_BORDERS=1` |
| `~/Applications/Omarchy Control Word Navigation.app` | Control-arrow helper |
| `~/Applications/Omarchy Shortcuts Widget.app` | Desktop widget |
| `~/Library/LaunchAgents/com.omarchy-macos.*.plist` | `aerospace_start`, `window_state_saver`, `shortcut_widget`, `control_word_navigation` |
| `~/Desktop/omarchy-shortcuts.png` | Rendered cheat sheet |
| `~/.omarchy-macos-backup/` | Pre-install config backups, install markers, canary attestation, symbolic-hotkey backup, retired LaunchAgents |

### Runtime state

| Path | Meaning |
|---|---|
| `$TMPDIR/omarchy_window_state_restore_active` | Manual restore running (SAV-3) |
| `$TMPDIR/omarchy_window_state_startup_restore_active` | Startup restore pending or running (SAV-4) |
| `$TMPDIR/omarchy_window_state_restore_incomplete` | Incomplete-restore marker (RST-6) |
| `$TMPDIR/omarchy_window_placement.lock` | Placement lock (PLC-2) |
| `$TMPDIR/omarchy_last_launch_placement` | Same-launch record (PLC-6) |
| `$TMPDIR/omarchy_explicit_placements` | `window-id\|bundle-id\|workspace` for explicitly moved windows; cleared by restore (APP-6) |
| `/tmp/omarchy_window_state.log`, `.log.1` | Shared diagnostic log and prior-day archive (DIAG-1) |

`$TMPDIR` falls back to `/tmp`. Check these markers before and after any live
restore, save or refresh.

## Platform constraints

- AeroSpace bindings cannot tell left from right Option, so side-specific
  chords live in skhd (KEY-1).
- macOS does not expose other processes' Accessibility trust to scripts, so
  BAR-7 infers health from behavior.
- AeroSpace's `debug-windows` output is not a stable API and must not be
  parsed in production.
- A rebuilt Swift helper usually needs its Accessibility entry removed and
  re-added before macOS trusts it again.
- `/bin/bash` is 3.2. Generated scripts and tests must run on it.
