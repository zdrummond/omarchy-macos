# omarchy-macos — Behavioral Specification

This file is the behavioral contract for the project. It states what the
installed system must do. The generator (`install.sh`) implements it, and the
fake tests in `tests/` verify it. When this spec and the implementation
disagree, the spec wins unless the disagreement is listed under
[Known deviations](#known-deviations). How to change the spec is described in
[docs/DEVELOPMENT.md](docs/DEVELOPMENT.md).

## Conventions

- Requirements have stable IDs such as `PLC-5`. An ID is never reused. If a
  requirement is removed, its ID moves to [Retired requirements](#retired-requirements).
- **MUST** and **MUST NOT** mark hard requirements. **SHOULD** marks a default
  that may be broken for a documented reason.
- **Verified by** names the fake tests that exercise the requirement.
  `none` marks a coverage gap. `live` means it can only be checked on a running
  machine, with the check described in the requirement.
- Workspace names below refer to the built-in display (slot `0`) unless stated.
- Tunable defaults are listed with their environment variable so tests can
  override them. Changing a default is a spec change.

## Goal and principles

Bring the [Omarchy](https://omarchy.org/) / Hyprland tiling workflow to Apple
Silicon macOS using native tooling and Homebrew packages, so Omarchy muscle
memory transfers.

- **Omarchy is canonical where macOS allows it.** Platform adaptations are
  deliberate, documented here, and tested. Upstream reference:
  <https://learn.omacom.io/2/the-omarchy-manual/53/hotkeys>.
- **Left Option is Super.** Right Option stays native macOS input.
- **macOS reliability first.** Automation must fail open: a stopped helper or
  missing permission leaves ordinary input and windows alone.
- **Catppuccin Mocha** colors, uniform 8 px gaps, no window animations, no Dock
  reliance.
- **One idempotent entry point.** `./omarchy.sh install` builds everything;
  `./omarchy.sh revert` undoes it.

| Tool | Linux equivalent | Role |
|---|---|---|
| [AeroSpace](https://github.com/nikitabobko/AeroSpace) | Hyprland | Tiling, focus, workspace placement |
| [skhd](https://github.com/koekeishiya/skhd) | Hyprland `bind` | Global hotkeys, side-specific Option |
| [SketchyBar](https://github.com/FelixKratz/SketchyBar) | Waybar | Per-monitor workspace bar and status |
| [JankyBorders](https://github.com/FelixKratz/JankyBorders) (optional) | Hyprland borders | Focused-window border |
| Raycast | walker/rofi | App launcher |

---

## KEY — Input and global keybindings

**KEY-1 Left Option is Super.** Every Omarchy global chord uses left Option
(`L⌥`) and MUST work in every app, including terminals. Right Option MUST NOT
be claimed by any Omarchy binding, so native Option-arrow text navigation,
Option-Shift-arrow selection and terminal Meta input keep working through it.
skhd owns the user-facing chords because AeroSpace cannot tell left from right
Option. The one exception is the Control+Option chords of KEY-8. They fire
with either Option key, because no text input uses Control+Option.
Verified by: `hotkey_alignment`.

**KEY-2 Command-Tab stays native.** Omarchy MUST NOT bind `⌘+Tab`. It remains
the macOS application switcher. Note that it switches between running apps,
and an app with no open windows shows none when chosen.
Verified by: `hotkey_alignment`.

**KEY-3 One owner per chord.** Each global chord MUST have exactly one owner
among AeroSpace, skhd, Raycast and macOS. Raycast's own Option-Space hotkey
must be disabled so skhd alone owns `L⌥+Space`. The macOS **New Chrome Window**
service shortcut is left to macOS.
Verified by: `hotkey_alignment`, `aerospace_config`.

**KEY-4 Native Input escape hatch.** `Fn+Escape` toggles Native Input mode.
While active, skhd claims only the exit chord and AeroSpace uses an empty
binding mode, so every other chord reaches macOS and the focused app.
SketchyBar shows a `Native Input` indicator and, on exit, returns to its
previous visibility unless a restore warning (BAR-6) still needs it. Login,
install/refresh and service restart MUST reset the mode to normal.
Verified by: `hotkey_alignment`, `sketchybar_lifecycle`.

**KEY-5 Installed key map.** The installed chords are listed in
[SHORTCUTS.md](SHORTCUTS.md), which MUST match the generated skhd and AeroSpace
bindings and the desktop widget (INS-6). `L⌥+Shift+<number>` MUST invoke the
move-and-follow helper, and `Control+Option+Shift+<number>` the move-without-follow
helper (KEY-8).
Verified by: `hotkey_alignment`, `goto_space`, `shortcut_widget_source`.

**KEY-6 skhd key literals.** The Equal and Minus resize chords MUST be emitted
as ANSI keycodes, because skhd 0.3.9 does not accept those names.
Verified by: `hotkey_alignment`.

**KEY-7 No pointer warp on focus.** Focus changes, including launch-placement
follow (PLC-9), MUST NOT move the pointer, so clicks land where the user aimed.
The one exception is WS-5.
Verified by: `space_switch_monitor` (exception only); otherwise none.

**KEY-8 Workspace chords that survive Secure Input.** While any app holds macOS
Secure Input (a focused password field, a terminal's Secure Keyboard Entry, or
an app that keeps it after losing focus), macOS hides keystrokes from skhd's
event tap, so the skhd chords stop working. Registered hotkeys are still
delivered. AeroSpace therefore owns these chords, and they MUST keep working
while another app holds Secure Input:
- `Control+Option+<number>` switches to that workspace on the monitor under
  the mouse, exactly as `L⌥+<number>` does (WS-2).
- `Control+Option+Shift+<number>` moves the focused window there without
  following (KEY-5, APP-6).

skhd MUST NOT bind these chords (KEY-3). Control is required because macOS
refuses to register Option-only and Option+Shift-only hotkeys. Native Input
(KEY-4) disables these chords too, through AeroSpace's empty binding mode.
Verified by: `hotkey_alignment`, `aerospace_config`; live: with another app
holding Secure Input (`./omarchy.sh secure-input` reports on), both chords act.

## TXT — Control-arrow word navigation

**TXT-1 Word movement.** `⌃+Left/Right` moves by word and `⌃+⇧+Left/Right`
selects by word in every app. A tail-position event tap rewrites only those
arrow events from Control to Option, in place, after skhd has seen the
original chord. It MUST NOT post or synthesize a second event. Native Input
(KEY-4) passes the original chords through unchanged.
Verified by: `control_word_canary`, `hotkey_alignment`.

**TXT-2 Fail open.** The helper MUST exit if macOS disables its event tap, and
its LaunchAgent MUST NOT restart it (no KeepAlive). A stopped, crashed,
timed-out or permission-denied helper leaves keyboard input untouched.
Verified by: `control_word_canary`.

**TXT-3 Canary-gated enablement.**
`./omarchy.sh control-word-navigation canary [seconds]` runs the helper with a
mandatory timeout and never enables it persistently. A pass is recorded as the
SHA-256 of the exact helper executable, written only after the tap survives
the full timeout. `enable` MUST refuse a missing or mismatched pass, and any
change to the executable invalidates both the pass and the enable marker.
`enable` succeeds only once launchd reports `state = running`. `status`
distinguishes loaded-but-stopped from running.
Verified by: `control_word_canary`, `status`.

**TXT-4 Native Space shortcuts.** Install/refresh MUST save the enabled flags
of macOS symbolic hotkeys 79–82 (Control-arrow Space switching) and then
disable them. Revert restores exactly those four flags.
Verified by: `hotkey_alignment`.

**TXT-5 Logging.** Helper startup, canary, timeout and fault messages go to
the shared rotated log (DIAG-1), never an unbounded dedicated log.
Verified by: `hotkey_alignment`.

## WS — Workspaces and monitors

**WS-1 Naming.** Workspaces are named `<monitor-slot><key>`, two digits. The
built-in display is slot `0` when present. Attached external displays take
slots `1`–`3` in AeroSpace monitor order. Key `0` is the tenth workspace
(`00`, `10`, …).
Verified by: `goto_space`, `space_state`.

**WS-2 Target monitor.** Number-row workspace chords resolve against the
monitor under the mouse, falling back to AeroSpace's focused monitor only when
the mouse monitor cannot be read. `L⌥+3` over the built-in display goes to
`03`; over the first external display it goes to `13`.
Verified by: `goto_space`, `space_switch_monitor`.

**WS-3 Force assignments.** Install/refresh generates AeroSpace
workspace-to-monitor assignments from the displays attached at that time:
`10`–`19` to the first external, `20`–`29` to the second, and `30`–`39` only
when a third is attached. Missing external slots MUST NOT be forced onto the
built-in display. Slot-0 workspaces are left unforced so the built-in display
keeps its visible workspace while an external display switches. The config uses
AeroSpace `config-version = 2` and lists exactly the force-assigned workspaces
as `persistent-workspaces`, so they exist while empty.
Verified by: `hotkey_alignment`, `space_switch_monitor`, `aerospace_config`.

**WS-4 Pin before activate.** Every monitor-scoped switch focuses the resolved
monitor and pins the requested workspace to it before activating it, so
workspaces land on the right display even when WS-3's assignments are stale.
Verified by: `space_switch_monitor`.

**WS-5 External-slot switch.** After switching to an external-slot workspace,
the helper restores the previously visible workspace on the other monitors,
returns focus to the target monitor and centers the mouse on it, so the next
number-row chord resolves against the same monitor (WS-2).
Verified by: `space_switch_monitor`.

## APP — App assignments

**APP-1 Assignment table.** These apps belong to a named slot-0 workspace.
Matching is by app-name substring unless a bundle ID is given.

| Workspace | Alias | Apps |
|---|---|---|
| `01` | Mail | any app whose name contains `Mail` (Apple Mail, the Gmail Chrome app) |
| `02` | Msg | Messages, Signal, Google Chat |
| `03` | Music | Spotify, Music |
| `04` | Terms | Ghostty, WezTerm, Warp, iTerm2 |
| `05` | Editors | Zed, Antigravity |
| `06` | Agents | Claude (`com.anthropic.claudefordesktop`), Claude Duet (`com.anthropic.aibo.macOS`), Gemini (`com.google.GeminiMacOS`), ChatGPT (name, or `com.openai.chat`) |

Apple TV is unassigned and MUST NOT match Music. Every other app is
unassigned. The table is implemented twice, in the placement shell helper and
the Perl window-state helper; both MUST agree.
Verified by: `aerospace_config`, `new_window_placement`, `window_state`.

**APP-2 Named and unnamed workspaces.** A named workspace is one with an
assignment and alias in APP-1 (`01`–`06` by default; aliases can be overridden
in `~/.config/sketchybar/space_aliases`). All others are unnamed. Key `0`
(`00`, `10`, …) is unnamed and reserved as the fallback destination.
Verified by: `new_window_placement`, `sketchybar_alias`.

**APP-3 Assigned workspaces are authoritative in restore.** Saved window state
may place unassigned apps but MUST NOT keep an assigned app away from its
APP-1 workspace during restore or repair. A restore (startup or manual) also
clears every explicit placement record (APP-6), so afterwards each assigned
window's home is its APP-1 workspace again.
Verified by: `window_state`, `startup_restore`.

**APP-4 Message workspace is reserved.** During startup repair and restore,
unassigned windows found on or saved to `02` move to `08`.
Verified by: `window_state`, `space_state`.

**APP-5 Assigned apps stay home.** Unless the user explicitly moves it, a
tiled window of an assigned app MUST appear only on its home workspace. Home
is the workspace the user last explicitly moved that window to (APP-6), or
otherwise its APP-1 workspace. This covers every newly detected window:
launches, windows of apps that are already running, windows opened in the
background, and existing windows that reappear after their app was hidden or
the window was minimized (AeroSpace re-detects these on the focused
workspace). Placement enforces it through PLC-5, PLC-7 and PLC-8. Floating
windows are exempt (PLC-3) so dialogs stay where the user is looking.
Verified by: `new_window_placement`.

**APP-6 Explicit placement.** The move chords `L⌥+Shift+<number>`,
`Control+Option+Shift+<number>` and `L⌥+Shift+Control+Arrow` record the moved
window's ID, bundle ID and new workspace in
`$TMPDIR/omarchy_explicit_placements`. A record names that window's home
(APP-5) until the same window is moved again or a restore clears the records
(APP-3). A record applies only while the window keeps the recorded bundle ID.
Records are not saved across reboot.
Verified by: `goto_space`, `new_window_placement`.

## PLC — New-window placement

**PLC-1 Single callback.** One AeroSpace catch-all `on-window-detected`
callback runs `new_window_placement.sh` for each new window. There MUST be no
per-app placement callbacks, Dock broker, Chrome helper or Accessibility
daemon in this path.
Verified by: `aerospace_config`, `retired_launch_helpers`.

**PLC-2 Serialization.** Placements are serialized by a lock so concurrent
windows see each other's moves. A placement waits up to about 3 s for the
lock, reclaims a stale lock once, and otherwise continues unserialized and
logs that it did.
Verified by: `new_window_placement`.

**PLC-3 Never placed.** These windows are never moved:
1. Windows already open when AeroSpace starts (startup restore owns them).
2. Windows that appear while a restore guard (SAV-3) or Native Input is active.
3. Windows AeroSpace floats (dialogs, sheets, popups).
4. Authentication UI and known Steam toasts (PLC-11, PLC-12).
5. Windows without an app bundle ID.

Verified by: `new_window_placement`, `aerospace_config`.

**PLC-4 Off-screen floating recovery.** A floating window on a visible
workspace that opens mostly outside every display (an app that quit while its
workspace was hidden can reopen in AeroSpace's hide corner) is centered on its
workspace's display through Accessibility, and the recovery is logged. It MUST
NOT change workspace or focus. Windows on hidden workspaces are left alone.
Without the compiled `window_onscreen` helper or Accessibility trust, the
window stays where it opened.
Verified by: `new_window_placement`.

**PLC-5 Destination.**
- An assigned app's destination is its home workspace (APP-5). If the window
  is already there, nothing moves.
- An unassigned app that opens on an unnamed workspace stays there.
- An unassigned app that opens on a named workspace targets the nearest empty
  unnamed workspace on the same monitor slot, by number-row key distance from
  the launch workspace, ties to the lower key. Key `0` is excluded from the
  candidates and is the fallback when none is empty. The new window itself
  does not count against emptiness.

Verified by: `new_window_placement`.

**PLC-6 Same launch.** For 2 s after an app's window is placed on workspace T
(`OMARCHY_LAUNCH_GROUP_MS`, default 2000), further new windows from that bundle
ID also move to T, without another follow.
Verified by: `new_window_placement`.

**PLC-7 App already here.** If the app already has an older window (lower
window ID) on the workspace where the new window appeared, the new window
stays and splits beside it (for example `⌘+N`). For an assigned app this
applies only when such an older window was explicitly placed on that
workspace (APP-6); the new window is then recorded as explicitly placed there
too. Otherwise an assigned app's window goes home (APP-5). Windows created in
the same launch have higher IDs and do not count.
Verified by: `new_window_placement`.

**PLC-8 Launch intent.** A window is a launch when its app is frontmost on the
workspace where it appeared, meaning the focused window's bundle ID and
workspace match. Focus is rechecked for up to 500 ms
(`OMARCHY_FRONT_WAIT_MS`).
- A launch moves to its destination and the view follows (PLC-9).
- An assigned app's window that is not a launch still moves home (APP-5), but
  without follow: the view and focus MUST NOT change.
- An unassigned app's window that is not a launch (a background app's window,
  or one created on a workspace the user is not looking at) stays, with no
  move and no follow.

Verified by: `new_window_placement`.

**PLC-9 Moves.** A launch move is one
`move-node-to-workspace --window-id <id> --focus-follows-window <target>`
command. A move without follow (PLC-6, PLC-8) is the same command without
`--focus-follows-window`. There is no separate focus command, settle delay,
re-check if an app later pulls focus back, or return when the window closes.
Verified by: `new_window_placement`.

**PLC-10 After a move.** After any placement move, an automatic save
is requested (SAV-2) and the responsive layout check (LAY-3) runs for the
window's final workspace.
Verified by: `new_window_placement`, `responsive_layout`.

**PLC-11 Steam toasts stay put.** Steam Helper windows with bundle ID
`com.valvesoftware.steam.helper` and titles matching
`notificationtoasts_<digits>_desktop` are floated where they appear and
skipped by placement and LAY-3. If floating fails they are still not moved.
Other Steam windows are not exempt. This does not change snapshot, restore or
repair filtering.
Verified by: `new_window_placement`.

**PLC-12 Authentication stays put.** 1Password windows are floated. macOS's
transient Touch ID agent (`coreautha`, `com.apple.LocalAuthentication.UIAgent`)
is floated and excluded from placement and follow. Each retained prompt is
logged with its workspace and focus context.
Verified by: `aerospace_config`, `new_window_placement`.

## LAY — Layout

**LAY-1 Gaps and normalization.** AeroSpace uses 8 px inner and outer gaps and
normalization that flattens nested containers and corrects opposite
orientations.
Verified by: none.

**LAY-2 No window animations.** Install sets `NSAutomaticWindowAnimationsEnabled`
to false and `NSWindowResizeTime` to 0.001.
Verified by: none.

**LAY-3 Responsive accordion.** A workspace switches to accordion layout when
its estimated split width falls below 640 points per window
(`OMARCHY_LAYOUT_MIN_TILE_WIDTH`). For a new window, placement finishes first.
The check then applies to the window's final workspace by window ID, and MUST
NOT change the temporary source workspace. After a layout replay or restore
(RST-1, RST-7, RST-8) it runs once for every workspace that has windows.
Verified by: `responsive_layout`, `topology_restore`.

## SAV — Saving window state

**SAV-1 Snapshot format.** Saved state lives in
`~/.config/aerospace/omarchy_window_state.json` (format version 2). It holds
one snapshot per display topology. Each snapshot records, per window: window
ID, workspace, app name, bundle ID and title. Each topology keeps its
previous 5 saves as history (`OMARCHY_WINDOW_STATE_HISTORY_LIMIT`).
Verified by: `window_state` (topology snapshots); history: none.

**SAV-2 Save triggers.**
- **Automatic, debounced 2 s:** a new window is detected, a launch placement
  moves a window, or a move-to-workspace or move-to-monitor chord runs.
- **Automatic, periodic:** every 15 minutes, from the window-state saver
  LaunchAgent.
- **Automatic, shutdown:** one best-effort save when launchd stops the saver
  at logout or shutdown.
- **Manual:** `./omarchy.sh save-window-state`.

Verified by: `window_state_saver`, `new_window_placement`, `goto_space`.

**SAV-3 Guards.** Automatic saves MUST be skipped while a restore guard
(manual or startup restore running) or the incomplete-restore marker (RST-6) is
present. Automatic saves MUST NOT replace an existing snapshot with an empty
window list. After the display topology changes, automatic saves MUST be
skipped until RST-8 has replayed the new topology's layout, so a drifted layout
never replaces a good one. A save skipped for this reason starts RST-8.
Automatic saves MUST also be skipped while the screen is locked or a display
reports no name (asleep), because most windows are missing from the list then.
Verified by: `window_state_saver`, `window_state`; empty-list rule: none.

**SAV-4 Startup pending guard.** At login the saver creates a pending startup
guard immediately, before window-detected events can save a partial layout.
The guard expires after 300 s (`OMARCHY_STARTUP_RESTORE_PENDING_MAX_SECONDS`)
if startup restore never takes it over, and stale restore-status UI is
cleared on expiry. A saver restart caused by `refresh` MUST NOT create this
guard, show `Restoring windows` or block saves.
Verified by: `window_state_saver`, `sketchybar_restore_status`.

**SAV-5 Manual save accepts the layout.** A manual save clears the
incomplete-restore marker.
Verified by: `window_state`.

## RST — Restore

**RST-1 Startup restore.** `startup_restore.sh` takes over the pending guard,
waits for AeroSpace, repairs detached-monitor workspaces (REP-1), and replays
the saved snapshot for the current topology. Apps can reopen their windows
well after AeroSpace starts, so replay keeps matching, about once a second
(`OMARCHY_STARTUP_WINDOW_RESTORE_DELAY`), until every saved window is matched
or the RST-6 grace period ends, whichever comes first. A window that appears
during the grace period is restored, not left where it opened.
`OMARCHY_STARTUP_WINDOW_RESTORE_ATTEMPTS` caps the attempts (default 300). If
the grace period is disabled, replay stops after 30 attempts.
Verified by: `startup_restore`, `window_state`.

**RST-2 Matching.** Saved windows are matched to live windows by app identity
and title first, then by app identity alone where that is unambiguous.
Verified by: `window_state`.

**RST-3 Legacy names.** Legacy single-digit saved workspaces are normalized to
slot-0 two-digit names before replay (`1` restores to `01`).
Verified by: `window_state`, `startup_restore`.

**RST-4 Ownership after replay.** After replay, APP-3 and APP-4 are applied
once. Unassigned apps MUST NOT remain on a named workspace. They move to the
nearest empty unnamed workspace on the same slot, ties to the lower key, key
`0` as the fallback. `02` keeps its `08` fallback.
Verified by: `startup_restore`, `window_state`.

**RST-5 No post-restore snapshot.** Startup restore refreshes SketchyBar labels
after moving windows but MUST NOT write a snapshot itself, so login-time app
creation cannot replace the pre-reboot state.
Verified by: `startup_restore`.

**RST-6 Partial layouts never replace a known-good snapshot.** If saved windows
remain unmatched, restore sets the incomplete marker, which blocks automatic
saves (SAV-3), and the bar shows `Restore incomplete` (BAR-6). After a grace
period of 120 s measured from the start of `startup_restore.sh`
(`OMARCHY_STARTUP_INCOMPLETE_CLEAR_DELAY`), the current layout is saved as the
accepted baseline and the marker is cleared. A manual save (SAV-5) or a later
successful restore also clears it. See [Known deviations](#known-deviations).
Verified by: `startup_restore`, `window_state`, `sketchybar_restore_status`.

**RST-7 Manual restore.** `./omarchy.sh restore-window-state` runs the same
replay and ownership logic on demand.
Verified by: `window_state`.

**RST-8 Monitor changes.** When a display is attached or removed, the layout
last saved for the new topology is replayed, so windows return to where they
were the last time those displays were connected.
- Replay starts once the topology has been unchanged for about 3 s
  (`OMARCHY_TOPOLOGY_SETTLE_SECONDS`). A display that drops and returns within
  that time changes nothing. The trigger is SketchyBar's display and wake
  events, or a save skipped by SAV-3.
- If the new topology has no snapshot, the layout saved before the change is
  remapped: displays are matched by name, and workspaces of detached displays
  map to slot `0`.
- Windows on detached slots move to slot `0`, and no window is replayed onto a
  detached slot. APP-3, APP-4 and RST-4 then apply.
- Non-empty workspaces are pinned to their slot's display.
- Replay MUST NOT steal focus. It runs no focus-changing command, with one
  exception: if it moved the focused window, or the focused workspace belongs to
  a detached display, the view follows. Even then it does nothing if the user
  has switched workspace since the replay started.
- Replay waits while the screen is locked, and ignores displays that report no
  name (asleep), because AeroSpace cannot see most windows then.
- After a display change AeroSpace can take several seconds to list every window
  again. Replay waits until every window in the layout saved before the change
  is listed, for at most 20 s (`OMARCHY_TOPOLOGY_WINDOWS_WAIT_SECONDS`).
- Saved windows that are no longer open are ignored. They do not set the
  incomplete marker (RST-6).
- Replay waits for a running restore or incomplete marker to clear.

Verified by: `topology_restore`, `window_state`, `sketchybar_display_reload`.

## REP — Workspace repair

**REP-1 Repair.** Repair moves windows from detached monitor-prefixed
workspaces back to slot `0`, moves visible legacy single-digit workspaces such
as `2` to the active monitor's slot-prefixed workspace such as `12`, and repins
any visible two-digit workspace shown on the wrong monitor. It runs during
startup restore and through `./omarchy.sh repair-spaces`.
Verified by: `space_repair_visible`, `space_state`.

## BAR — SketchyBar

**BAR-1 Per-monitor bars.** Each display's bar shows only its own monitor
slot's workspaces. SketchyBar display IDs are resolved separately from
AeroSpace monitor IDs. Display topology changes reload the bar, at most once
per 15 s (`OMARCHY_SKETCHYBAR_DISPLAY_RELOAD_INTERVAL`).
Verified by: `sketchybar_display`, `sketchybar_display_reload`.

**BAR-2 Workspace labels.** Active workspaces are blue, inactive workspaces with
windows are mauve, and empty workspaces are dimmed. Slot `0` shows the APP-1
aliases; external slots show numbers or app names. A named workspace holding
only apps not assigned to it shows those app names instead of its alias.
Verified by: `sketchybar_alias`, `sketchybar_ordering`.

**BAR-3 Stable order.** Configuration builds are serialized, only the
configuration build creates space items, and every completed build restores
number-row order (`1`…`0`).
Verified by: `sketchybar_ordering`, `sketchybar_lifecycle`.

**BAR-4 Hidden by default.** The bar starts hidden and `L⌥+Z` toggles it.
Workspace switches hide it again unless Native Input or a restore warning needs
it. Press-to-peek MUST stay disabled; its polling made SketchyBar unresponsive
on multi-monitor setups.
Verified by: `sketchybar_restore_status`; press-to-peek: none.

**BAR-5 Front app and status items.** The left side shows
`<workspace> <app name>` for the focused window. The right side shows Wi-Fi
SSID, battery with color-coded icons, and a clock.
Verified by: none.

**BAR-6 Restore status.** During startup restore the bar shows
`Restoring windows`, then returns to its previous visibility. If restore is
incomplete it stays visible with `Restore incomplete` until RST-6 clears.
Clearing MUST hide every restore-status item, including per-monitor items like
`restore_status.0`, and remove stale labels and backgrounds, even when
AeroSpace monitor discovery is unavailable. An RST-8 replay or manual restore
MUST NOT show `Restoring windows`, and a refresh that overlaps the end of
startup restore MUST NOT leave it showing. Status and label updates are
bounded (5 s): a hung query may skip an update but MUST NOT block restore
cleanup or the incomplete-marker expiry.
Verified by: `sketchybar_restore_status`.

**BAR-7 Accessibility warning.** When no restore is active, the status item
shows `AX: …` if a component's Accessibility grant appears stale. Because
macOS does not expose other processes' trust to scripts, the check uses
health signals such as AeroSpace's ability to list windows. Unverifiable
components are reported as unknown, not failed. While a warning is visible,
one watcher rechecks every 30 s and exits when it clears.
Verified by: `accessibility_status`, `sketchybar_restore_status`.

**BAR-8 Optional borders.** With `OMARCHY_ENABLE_BORDERS=1` at install or
refresh, JankyBorders draws a 3 px mauve border on the focused window and
surface0 on others. Without it, borders are not installed or started.
Verified by: none.

## DIAG — Diagnostics

**DIAG-1 Shared log.** Diagnostics go to `/tmp/omarchy_window_state.log`, which
rotates daily and keeps only the current log and one prior-day archive
(`.log.1`).
Verified by: `window_state_saver`.

**DIAG-2 Placement decisions.** Each placement decision is logged with window
ID, app identity, source and target workspaces, whether the view followed,
and the reason a window stayed (floating, app already on workspace, app not
frontmost, exemption or guard).
Verified by: `new_window_placement`.

**DIAG-3 Workspace changes.** Every focused-workspace change logs the previous
and new workspace, focused monitor, focused window and time since the prior
change. Changes within 2 s are marked `rapid=yes` and include the preceding
transition.
Verified by: `workspace_change_log`.

**DIAG-4 Diagnostic commands.** `status` reports install and service state,
including services whose Homebrew tap is no longer trusted. `accessibility`
reports stale Accessibility grants (BAR-7). `secure-input [--watch]` reports
the macOS Secure Input owner, its parent chain and any matching windows.
Verified by: `status`, `accessibility_status`.

## INS — Install, refresh and revert

**INS-1 Entry points.** `./omarchy.sh` is the stable entry point and
delegates to `install.sh`. Both take no action without a subcommand.
Generated files under `~/.config`, `~/Library/LaunchAgents` and related paths
are outputs: they are rewritten by install/refresh and never edited as source.
Verified by: none.

**INS-2 Install.** Install backs up existing AeroSpace, skhd, SketchyBar and
borders configs to `~/.omarchy-macos-backup`, writes all configuration inline
from `install.sh`, applies LAY-2, starts the core services with
`brew services`, and leaves `~/.omarchy-macos-backup/.installed` to prevent a
duplicate install.
Verified by: none.

**INS-3 Refresh.** `refresh` rewrites generated configuration and helpers and
restarts services without reinstalling packages. It is the deployment path
for generator changes.
Verified by: `retired_launch_helpers`.

**INS-4 LaunchAgents.** Install/refresh loads an AeroSpace login agent, the
window-state saver (SAV-2, SAV-4, DIAG-1) and the shortcut widget (INS-6). The
Control-arrow agent is installed but enabled only through TXT-3.
Verified by: `window_state_saver`, `shortcut_widget_source`, `control_word_canary`.

**INS-5 Retired helpers.** Install, refresh and revert boot out and delete the
legacy Chrome rehome daemon and the Dock launch broker (apps, LaunchAgents,
authorization marker and generated sources), and remove the superseded
`assigned_window_rehome.sh`, `unassigned_window_rehome.sh` and
`rehomed_window_close_watch.sh`. The old SketchyBar `bar_toggle` LaunchAgent
is unloaded if present. If an earlier refresh connected the user's
`New Chrome Window` Automator service to the broker, the original action is
restored from backup only if the managed copy is unchanged; a customized
workflow is left alone with one warning. The service shortcut is never
changed.
Verified by: `retired_launch_helpers`.

**INS-6 Shortcut widget.** Install/refresh and `./omarchy.sh shortcuts-widget`
regenerate `~/Desktop/omarchy-shortcuts.png` and run a click-through,
desktop-level cheat sheet. Its LaunchAgent starts the app through
LaunchServices, records its child PID for exact cleanup, logs launch and render
failures, and redraws after display changes. It lists actionable chords only.
AeroSpace has no shortcut-reference command, so the widget has no hotkey.
Verified by: `shortcut_widget_source`.

**INS-7 Revert.** `revert` stops services, unloads Omarchy LaunchAgents,
removes generated configuration (including `~/.config/aerospace` and the saved
window state in it), restores the backups and TXT-4's flags, uninstalls
AeroSpace, skhd and SketchyBar (and JankyBorders if Omarchy installed it), and
removes the install marker.
Verified by: `retired_launch_helpers`, `hotkey_alignment`.

---

## Out of scope

- Slack and Discord workspace assignment. A commented example is left in the
  generated AeroSpace config for the user to enable.
- Documents under `docs/proposals/` describe possible future behavior. They
  are not part of this contract until their requirements are added here.

## Known deviations

Places where the implementation does not yet meet this spec. Each has an open
issue, and fixing it means making the code match the requirement, or changing
the requirement on purpose.

| Requirement | Deviation | Issue |
|---|---|---|
| RST-6, SAV-3 | When the grace period ends with no windows open, the timeout save writes an empty snapshot and re-enables automatic saves. A slow login can lose the pre-reboot layout. | [#4](https://github.com/zdrummond/omarchy-macos/issues/4) |
| RST-1 | Windows that appear after the grace period ends are never matched to the saved snapshot, so unassigned apps reopened very late at login stay where macOS puts them. (Assigned apps go home through APP-5.) | [#4](https://github.com/zdrummond/omarchy-macos/issues/4) |
| SAV-1 | History is count-based, so a burst of automatic saves can evict the last good snapshot within minutes. | [#4](https://github.com/zdrummond/omarchy-macos/issues/4) |

Verification caveat: some fake tests use bare `[[ ]]` assertions, which do not
fail under macOS bash 3.2 with `set -e`, so a "Verified by" entry may
overstate coverage until
[#2](https://github.com/zdrummond/omarchy-macos/issues/2) is fixed.

## Retired requirements

None have been retired since IDs were introduced. Earlier removed behavior
(the Dock launch broker, the Chrome rehome daemon and automatic close-return)
is recorded in [docs/history/2026-10-dialog-focus.md](docs/history/2026-10-dialog-focus.md).
