#!/usr/bin/env bash
# SPEC RST-8: layouts follow the attached displays. Runs the real replay,
# window-state and workspace helpers against a stateful fake AeroSpace.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/omarchy-topology-restore-test.XXXXXX")"
trap 'rm -rf "$TMP_ROOT"' EXIT

export HOME="$TMP_ROOT/home"
export TMPDIR="$TMP_ROOT/tmp"
CONFIG_DIR="$HOME/.config/aerospace"
export FAKE_DIR="$TMP_ROOT/fake"
export OMARCHY_WINDOW_STATE_LOG="$TMP_ROOT/window_state.log"
export OMARCHY_AEROSPACE_BIN="$TMP_ROOT/aerospace"
export OMARCHY_TOPOLOGY_SETTLE_SECONDS=1
export OMARCHY_TOPOLOGY_WINDOWS_WAIT_SECONDS=2
export OMARCHY_TOPOLOGY_LOCK_POLL_SECONDS=0.2
export OMARCHY_IOREG_BIN="$TMP_ROOT/ioreg"
export OMARCHY_WINDOW_STATE_DEBOUNCE_SECONDS=0
mkdir -p "$CONFIG_DIR" "$TMPDIR" "$FAKE_DIR"
: > "$OMARCHY_WINDOW_STATE_LOG"

extract() {
  awk -v tag="$1" 'index($0, "<< \x27" tag "\x27") {in_block=1; next} $0 == tag {exit} in_block {print}' "$ROOT/install.sh" > "$2"
  [[ -s "$2" ]] || { printf 'could not extract %s\n' "$1" >&2; exit 1; }
  chmod +x "$2"
}
extract SPACE_STATE_EOF "$CONFIG_DIR/omarchy_space_state.sh"
extract WINDOW_STATE_PERL_EOF "$CONFIG_DIR/window_state.pl"
extract WINDOW_STATE_WRAPPER_EOF "$CONFIG_DIR/window_state.sh"
extract WINDOW_STATE_DEBOUNCED_SAVER_EOF "$CONFIG_DIR/window_state_debounced_save.sh"
extract RESPONSIVE_LAYOUT_EOF "$CONFIG_DIR/responsive_layout.sh"
export OMARCHY_MONITOR_FRAME_BIN=/nonexistent OMARCHY_LAYOUT_FALLBACK_WIDTH=1728
extract TOPOLOGY_RESTORE_EOF "$CONFIG_DIR/topology_restore.sh"

# windows: id|workspace|app|bundle|title    monitors: id|name
# focus, focusws: focused window and workspace    focuslog: focus-changing calls
# switch: "window|workspace" the user switches to during the next move
# visible, wsmon: one "monitor|workspace" or "workspace|monitor" per line
cat > "$OMARCHY_AEROSPACE_BIN" <<'PY'
#!/usr/bin/env python3
import os, sys
d = os.environ["FAKE_DIR"]
def rows(name):
    try: return [l.rstrip("\n").split("|") for l in open(f"{d}/{name}") if l.strip()]
    except FileNotFoundError: return []
def write(name, rs): open(f"{d}/{name}", "w").write("".join("|".join(r) + "\n" for r in rs))
def opt(flag): return args[args.index(flag) + 1] if flag in args else None
cmd, args = sys.argv[1], sys.argv[2:]
mons, wins = rows("monitors"), rows("windows")
wsmon, visible = dict(rows("wsmon")), dict(rows("visible"))
focus = (rows("focus") or [[""]])[0][0]
focusws = (rows("focusws") or [[""]])[0][0]
if cmd in ("focus", "workspace", "focus-monitor"): open(f"{d}/focuslog", "a").write(" ".join([cmd] + args) + "\n")
ids = [m[0] for m in mons]
def mon(ws): return wsmon.get(ws) if wsmon.get(ws) in ids else ids[0]
fmt = opt("--format") or ""
def show(values):
    out = fmt
    for k, v in values.items(): out = out.replace("%{" + k + "}", v)
    print(out)
if cmd == "list-monitors":
    for m in mons: show({"monitor-id": m[0], "monitor-name": m[1], "monitor-appkit-nsscreen-screens-id": m[0]})
elif cmd == "layout":
    open(f"{d}/layouts", "a").write(" ".join([next(w[1] for w in wins if w[0] == opt("--window-id"))] + args) + "\n")
elif cmd == "list-windows" and "--count" in args:
    print(sum(w[1] == opt("--workspace") for w in wins))
elif cmd == "list-windows":
    for w in wins:
        if "--focused" in args and w[0] != focus: continue
        if opt("--workspace") and w[1] != opt("--workspace"): continue
        show({"window-id": w[0], "workspace": w[1], "app-name": w[2], "app-bundle-id": w[3], "window-title": w[4], "window-layout": "floating" if w[2] == "Floaty" else "h_tiles", "monitor-id": mon(w[1])})
elif cmd == "list-workspaces":
    ws = focusws if "--focused" in args else visible.get(opt("--monitor") or ids[0])
    if "--focused" in args: fmt = "%{workspace}"
    if ws: show({"workspace": ws})
elif cmd == "move-node-to-workspace":
    for w in wins:
        if w[0] == opt("--window-id"): w[1] = args[-1]
    write("windows", wins)
    # Like AeroSpace: focus stays on the workspace, not on the moved window.
    if focus == opt("--window-id") and args[-1] != focusws:
        write("focus", [[next((w[0] for w in wins if w[1] == focusws), "")]])
    if rows("switch"):
        s = rows("switch")[0]; write("focus", [[s[0]]]); write("focusws", [[s[1]]]); os.remove(f"{d}/switch")
elif cmd == "move-workspace-to-monitor":
    wsmon[opt("--workspace")] = args[-1]; visible[args[-1]] = opt("--workspace")
    write("wsmon", wsmon.items()); write("visible", visible.items())
elif cmd == "workspace":
    visible[mon(args[0])] = args[0]; write("visible", visible.items()); write("focusws", [[args[0]]])
elif cmd == "focus":
    write("focus", [[opt("--window-id")]])
    write("focusws", [[w[1]] for w in wins if w[0] == opt("--window-id")])
elif cmd != "focus-monitor":
    sys.exit(f"unexpected fake aerospace command: {cmd}")
PY
chmod +x "$OMARCHY_AEROSPACE_BIN"

fail() { printf '%s\n--- log\n' "$1" >&2; cat "$OMARCHY_WINDOW_STATE_LOG" >&2; exit 1; }
monitors() { printf '%s\n' "$@" > "$FAKE_DIR/monitors"; }
put() { awk -F'|' -v OFS='|' -v id="$1" -v ws="$2" '$1 == id {$2 = ws} {print}' "$FAKE_DIR/windows" > "$FAKE_DIR/w" && mv "$FAKE_DIR/w" "$FAKE_DIR/windows"; }
expect() {
  local label="$1" actual
  shift
  actual="$(cut -d'|' -f1,2 "$FAKE_DIR/windows" | paste -sd' ' -)"
  [[ "$actual" == "$*" ]] || fail "$label: expected $*, got $actual"
}
replay() { : > "$FAKE_DIR/focuslog"; "$CONFIG_DIR/topology_restore.sh"; }
look_at() { printf '%s\n' "$1" > "$FAKE_DIR/focus"; printf '%s\n' "$2" > "$FAKE_DIR/focusws"; }
expect_focus() {
  [[ "$(cat "$FAKE_DIR/focus")|$(cat "$FAKE_DIR/focusws")" == "$2" ]] || fail "$1: focus is $(cat "$FAKE_DIR/focus")|$(cat "$FAKE_DIR/focusws"), expected $2"
}
no_focus_calls() { [[ ! -s "$FAKE_DIR/focuslog" ]] || fail "$1: replay changed focus: $(cat "$FAKE_DIR/focuslog")"; }
printf '#!/bin/sh\n[ -e "%s/locked" ] && printf "<key>CGSSessionScreenIsLocked</key>\\n<true/>\\n"\nexit 0\n' "$FAKE_DIR" > "$OMARCHY_IOREG_BIN"
chmod +x "$OMARCHY_IOREG_BIN"

LAPTOP="1|Built-in Retina Display"
DESK="2|Desk Display"

monitors "$LAPTOP"
printf '%s\n' \
  '10|08|Notes|com.apple.Notes|Scratch' \
  '11|05|Zed|dev.zed.Zed|code' \
  '12|09|Safari|com.apple.Safari|Docs' > "$FAKE_DIR/windows"
printf '1|08\n' > "$FAKE_DIR/visible"
look_at 12 09
"$CONFIG_DIR/window_state.sh" save auto periodic >/dev/null

# Nothing changed: nothing moves.
replay
expect 'unchanged displays' '10|08 11|05 12|09'

# A display never seen before keeps the current layout.
monitors "$LAPTOP" "$DESK"
printf '2|1\n' >> "$FAKE_DIR/visible"
replay
expect 'new display' '10|08 11|05 12|09'
no_focus_calls 'new display'
expect_focus 'new display' '12|09'

# The user arranges the desk display, and it is saved.
put 10 17; put 12 18
printf '17|2\n18|2\n' > "$FAKE_DIR/wsmon"
"$CONFIG_DIR/window_state.sh" save auto periodic >/dev/null

# Unplugged: back to the laptop layout. The assigned app that drifted goes
# home, and a window opened at the desk leaves the detached slot.
printf '13|19|Preview|com.apple.Preview|Paper\n' >> "$FAKE_DIR/windows"
put 11 00
monitors "$LAPTOP"
printf '1|17\n' > "$FAKE_DIR/visible"
look_at 10 17
replay
expect 'unplugged' '10|08 11|05 12|09 13|09'
# The focused window was on the removed display, so the view follows it.
expect_focus 'unplugged' '10|08'

# Plugged back in: back to the desk layout, on the desk display. The app
# closed meanwhile must not mark the restore incomplete.
awk -F'|' '$1 != 12' "$FAKE_DIR/windows" > "$FAKE_DIR/w" && mv "$FAKE_DIR/w" "$FAKE_DIR/windows"
: > "$FAKE_DIR/wsmon"
monitors "$LAPTOP" "$DESK"
printf '1|08\n2|1\n' > "$FAKE_DIR/visible"
# The user switches to another window while the replay runs: leave them there.
printf '13|09\n' > "$FAKE_DIR/switch"
replay
no_focus_calls 'user switched during replay'
expect_focus 'user switched during replay' '13|09'
expect 'plugged back in' '10|17 11|05 13|09'
grep -qx '17|2' "$FAKE_DIR/wsmon" || fail 'workspace 17 was not pinned to the desk display'
[[ ! -e "$TMPDIR/omarchy_window_state_restore_incomplete" ]] || fail 'replay set the incomplete marker'

# A snapshot that recorded a detached slot never replays onto it.
/usr/bin/perl -MJSON::PP -0777 -i -pe '
  my $s = decode_json($_);
  $_->{workspace} = $_->{raw_workspace} = "17"
    for grep { $_->{window_id} == 10 } @{$s->{snapshots}{"0:built-in:Built-in Retina Display"}{windows}};
  $_ = encode_json($s);' "$CONFIG_DIR/omarchy_window_state.json"
monitors "$LAPTOP"
printf '1|08\n' > "$FAKE_DIR/visible"
replay
expect 'polluted snapshot' '10|07 11|05 13|09'

# A sleeping display has no name; that is not a monitor change.
settled="$(cat "$TMPDIR/omarchy_window_settled_topology")"
monitors '1|'
OMARCHY_TOPOLOGY_SETTLE_MAX_SECONDS=2 replay
expect 'display asleep' '10|07 11|05 13|09'
[[ "$(cat "$TMPDIR/omarchy_window_settled_topology")" == "$settled" ]] || fail 'sleeping display was recorded as a topology'

# Locked: wait, then replay after unlock.
monitors "$LAPTOP" "$DESK"
touch "$FAKE_DIR/locked"
replay &
sleep 3
expect 'locked' '10|07 11|05 13|09'
rm -f "$FAKE_DIR/locked"
wait
expect 'after unlock' '10|17 11|05 13|09'
monitors "$LAPTOP"
replay
expect 'back on the laptop' '10|07 11|05 13|09'

# AeroSpace lists windows again only some seconds after the change, on whatever
# workspace is focused. Replay waits for them.
monitors "$LAPTOP" "$DESK"
replay
expect 'desk again' '10|17 11|05 13|09'
"$CONFIG_DIR/window_state.sh" save auto periodic >/dev/null
cp "$FAKE_DIR/windows" "$TMP_ROOT/all"
awk -F'|' '$1 == 11' "$TMP_ROOT/all" > "$FAKE_DIR/windows"
monitors "$LAPTOP"
OMARCHY_TOPOLOGY_WINDOWS_WAIT_SECONDS=15 replay &
sleep 5
awk -F'|' -v OFS='|' '{$2 = "17"} {print}' "$TMP_ROOT/all" > "$FAKE_DIR/w" && mv "$FAKE_DIR/w" "$FAKE_DIR/windows"
wait
expect 'windows listed late' '10|07 11|05 13|09'

# SPEC LAY-3: a workspace the replay leaves crowded becomes an accordion,
# through a tiled window; the others keep their tiles.
monitors "$LAPTOP" "$DESK"
replay
cp "$FAKE_DIR/windows" "$TMP_ROOT/all"
printf '%s\n' '20|17|Floaty|x.floaty|f' '21|17|Preview|com.apple.Preview|a' '22|17|Preview|com.apple.Preview|b' |
  cat - "$TMP_ROOT/all" > "$FAKE_DIR/windows"
monitors "$LAPTOP"
: > "$FAKE_DIR/layouts"
look_at 13 09
replay
[[ "$(cat "$FAKE_DIR/layouts")" == '07 --window-id 21 accordion horizontal vertical' ]] ||
  fail "crowded workspace layouts: $(cat "$FAKE_DIR/layouts")"
no_focus_calls 'layout check'
cp "$TMP_ROOT/all" "$FAKE_DIR/windows"; put 10 07

# Never while another restore runs.
monitors "$LAPTOP" "$DESK"
touch "$TMPDIR/omarchy_window_state_startup_restore_active"
OMARCHY_TOPOLOGY_GUARD_WAIT_SECONDS=1 replay
expect 'startup restore active' '10|07 11|05 13|09'
rm -f "$TMPDIR/omarchy_window_state_startup_restore_active"

# A stale lock does not block replay.
mkdir "$TMPDIR/omarchy_topology_restore.lock"
printf '999999\n' > "$TMPDIR/omarchy_topology_restore.lock/pid"
replay
expect 'stale lock' '10|17 11|05 13|09'
[[ ! -e "$TMPDIR/omarchy_topology_restore.lock" ]] || fail 'replay left its lock behind'

printf 'topology_restore_fake.sh: all checks passed\n'
