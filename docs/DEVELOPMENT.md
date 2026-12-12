# Development Guide

This project uses spec-driven development. [SPEC.md](../SPEC.md) is written
first and is the contract; fake tests prove the contract; `install.sh`
implements it. This guide explains the loop, the rules for changing the spec,
and what "done" means.

## Sources of truth

In order of authority:

1. `SPEC.md`: required behavior, with requirement IDs and known deviations.
2. `tests/*_fake.sh`: executable checks of that behavior.
3. `install.sh`: the implementation.
4. `SHORTCUTS.md` and `README.md`: user-facing descriptions derived from the
   spec. They must agree with it but never add rules.
5. `docs/proposals/`: possible future behavior, not contract.
6. `docs/history/`: closed investigations, kept for evidence.

When documents disagree, the higher one wins. When the code disagrees with
the spec, either the code is wrong (fix it, or list a known deviation), or the
spec is wrong (change it deliberately through the loop below). Never resolve
the disagreement silently.

For Omarchy compatibility, compare with the current upstream manual, not
remembered bindings:
<https://learn.omacom.io/2/the-omarchy-manual/53/hotkeys>
([Markdown](https://learn.omacom.io/2/the-omarchy-manual/53/hotkeys.md)).

## The loop

Every behavior change, including bug fixes, goes through these steps.

### 1. Issue

Open or pick up a GitHub issue on `zdrummond/omarchy-macos`
(`gh issue list -R zdrummond/omarchy-macos`, `gh issue view <n> -R …`; always
pass `-R`, see AGENTS.md). Label it `bug` or `enhancement`. Record the observed
behavior, the cause if known (with evidence from the diagnostics log), and
acceptance criteria. Name the requirement IDs involved.

### 2. Spec

Decide what the system must do, then edit `SPEC.md` before the code:

- **New behavior:** add a requirement with the next free ID in its section.
- **Changed behavior:** edit the requirement in place and keep its ID.
- **Removed behavior:** move the ID to *Retired requirements* with the reason.
- **Bug where the spec is right:** no spec text changes. If the fix will not
  land in the same change, add a row to *Known deviations* that links the issue.
- Give every requirement a **Verified by** line. Write `none` rather than
  leaving a gap unstated.

Write requirements as observable behavior ("the window MUST NOT change
workspace"), not implementation steps. Put the reason in the same paragraph
when it is not obvious. Name tunable defaults and their environment variables.

| Prefix | Area |
|---|---|
| `KEY` | Input and global keybindings |
| `TXT` | Control-arrow word navigation |
| `WS` | Workspaces and monitors |
| `APP` | App assignments |
| `PLC` | New-window placement |
| `LAY` | Layout |
| `SAV` | Saving window state |
| `RST` | Restore |
| `REP` | Workspace repair |
| `BAR` | SketchyBar |
| `DIAG` | Diagnostics |
| `INS` | Install, refresh, revert |

### 3. Tests

Add or change a fake test that fails against the current generator and passes
once the requirement is met. Reference the requirement ID in a comment next to
the assertion. Update the requirement's **Verified by** line.

Fake tests extract generated scripts from `install.sh` and run them with fake
`aerospace`, `sketchybar`, `launchctl` and similar binaries plus temporary
state. They must never touch the live window layout, launchd or the Services
registry.

Rules for test code:

- Scripts run under macOS `/bin/bash` 3.2. A failing bare `[[ … ]]` does not
  stop a script under `set -e` there, so make every assertion fail explicitly:
  `[[ … ]] || fail "…"` (see [#2](https://github.com/zdrummond/omarchy-macos/issues/2)).
- Prefer exact expected command transcripts over loose greps.

### 4. Generator

Implement the change in `install.sh`. Keep helpers small and logged: decisions
that move windows or change focus must write a reason to the shared log
(DIAG-2). Keep duplicated logic, such as the APP-1 table in shell and Perl, in
agreement.

### 5. Checks

```bash
bash -n install.sh
bash tests/<area>_fake.sh                                        # focused
for t in tests/*_fake.sh; do bash "$t" || exit 1; done           # full suite
scripts/check_spec_drift.sh                                      # before commit
```

`hotkey_alignment` and `new_window_placement` compile Swift helpers. Inside a
sandbox that blocks the Swift compiler's cache directory they fail with
`couldn't create cache file … Operation not permitted`. Run them where the
compiler can write its cache.

`check_spec_drift.sh` does two things:

- It fails if a requirement ID is defined twice in `SPEC.md`, or if the docs or
  tests cite an ID that `SPEC.md` does not define.
- It fails when a diff to `install.sh`, `omarchy.sh`, `README.md` or a test
  mentions restore, save, workspace, keybinding or service behavior without a
  `SPEC.md` change. If the spec is genuinely unaffected, say why in the commit
  message.

### 6. Commit

One logical change per commit: spec, tests, generator and user docs together.
Reference the issue (`Fixes #<n>` when the commit completes it) and the
requirement IDs touched.

### 7. Deploy

Deploy only when the task calls for it:

```bash
./omarchy.sh refresh
```

Before and after, record the restore guard and incomplete markers
([runtime state](ARCHITECTURE.md#runtime-state)). Refresh restarts the saver,
whose shutdown save rewrites the baseline snapshot, so back up
`~/.config/aerospace/omarchy_window_state.json` first when the layout matters.
A rebuilt Swift helper may need its Accessibility entry re-added.

### 8. Verify live and close

A fix is not done until its live behavior is verified. Reproduce the original
scenario, check the diagnostics log, and record the result as an issue
comment. The issue closes when the `Fixes` commit reaches `main`. Close by
hand, with a reason, only when no commit finishes it.

## Working with live state

- Diagnose first with the logs (`/tmp/omarchy_window_state.log` and `.log.1`),
  read-only AeroSpace queries (`aerospace list-windows --all`,
  `list-workspaces --focused`) and fake tests.
- Do not run `restore-window-state`, `save-window-state` or `repair-spaces`
  against the live layout unless the task requires it and the effect on the
  saved baseline is understood.
- When a restore or save problem touches live state, report the observed
  cause, the commands run, the guard-file state, and whether the saved
  baseline changed.
- Useful read-only commands: `./omarchy.sh status`,
  `./omarchy.sh accessibility`, `./omarchy.sh secure-input`,
  `./omarchy.sh control-word-navigation status`.

## Issues and privacy

Track all work in GitHub Issues. Do not keep TODO files, Markdown checklists
or plan documents in the repo as a task list. Proposals in `docs/proposals/`
explain designs; the work they imply is tracked by issues.

The repository is public. Issues, commits and docs must not contain names,
message or window titles, email addresses or account details copied from the
live window list or logs. Workspace numbers, bundle IDs and window IDs are
fine.

## Definition of done

A behavior change is done when all of these agree and are recorded:

- `SPEC.md` describes it, with updated **Verified by** lines and no stale
  known deviation.
- Fake tests cover it and the full suite passes.
- `install.sh` implements it, and `bash -n` and the drift check pass.
- `SHORTCUTS.md`, `README.md` and the desktop widget match, where affected.
- If deployed: refresh ran, guard state and baseline impact were recorded,
  and live verification is noted on the issue.
