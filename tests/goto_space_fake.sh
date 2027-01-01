#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/omarchy-goto-space-test.XXXXXX")"
trap 'rm -rf "$TMP_ROOT"' EXIT

export HOME="$TMP_ROOT/home"
CONFIG_DIR="$HOME/.config/aerospace"
SKETCHY_DIR="$HOME/.config/sketchybar/plugins"
FAKE_BIN="$TMP_ROOT/bin"
LOG_FILE="$TMP_ROOT/calls.log"

mkdir -p "$CONFIG_DIR" "$SKETCHY_DIR" "$FAKE_BIN"

awk '/cat > "\$AEROSPACE_DIR\/goto_space.sh" << '\''GOTO_SPACE_EOF'\''/{in_block=1; next} /^GOTO_SPACE_EOF$/{exit} in_block{print}' \
  "$ROOT/install.sh" > "$CONFIG_DIR/goto_space.sh"
chmod +x "$CONFIG_DIR/goto_space.sh"

cat > "$CONFIG_DIR/omarchy_space_state.sh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail

omarchy_workspace_for_key() {
  printf '0%s\n' "$1"
}

omarchy_monitor_id_for_slot() {
  [ "$1" = "0" ] || return 1
  printf '1\n'
}

omarchy_repair_detached_monitor_workspaces() {
  printf 'repair\n' >> "$OMARCHY_TEST_LOG"
}

omarchy_switch_workspace_on_slot_monitor() {
  printf 'switch:%s\n' "$1" >> "$OMARCHY_TEST_LOG"
}

omarchy_record_explicit_placement() {
  printf 'explicit:%s:%s:%s\n' "$1" "$2" "${3:-}" >> "$OMARCHY_TEST_LOG"
}
EOF

cat > "$FAKE_BIN/aerospace" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
printf 'aerospace:%s\n' "$*" >> "$OMARCHY_TEST_LOG"
if [[ "$*" == "list-windows --focused --format %{window-id}|%{app-bundle-id}" ]]; then
  printf '99|com.example.app\n'
fi
EOF
chmod +x "$FAKE_BIN/aerospace"

cat > "$CONFIG_DIR/window_state_debounced_save.sh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
printf 'save:%s\n' "${1:-}" >> "$OMARCHY_TEST_LOG"
EOF

cat > "$CONFIG_DIR/responsive_layout.sh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
printf 'responsive:%s\n' "${1:-}" >> "$OMARCHY_TEST_LOG"
EOF

cat > "$SKETCHY_DIR/hide_bar.sh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
printf 'hide-bar\n' >> "$OMARCHY_TEST_LOG"
EOF

chmod +x "$CONFIG_DIR"/*.sh "$SKETCHY_DIR"/*.sh
export PATH="$FAKE_BIN:$PATH"
export OMARCHY_TEST_LOG="$LOG_FILE"

"$CONFIG_DIR/goto_space.sh" 5 --move
# APP-6: explicit moves record the moved window's new home.
expected=$'repair\naerospace:list-windows --focused --format %{window-id}|%{app-bundle-id}\naerospace:move-node-to-workspace 05\nexplicit:99:com.example.app:05\nsave:move-node-to-workspace-05\nresponsive:move-node-to-workspace-05'
actual="$(cat "$LOG_FILE")"
[[ "$actual" == "$expected" ]] || { printf 'expected:\n%s\nactual:\n%s\n' "$expected" "$actual" >&2; exit 1; }

: > "$LOG_FILE"
"$CONFIG_DIR/goto_space.sh" 7 --move-follow
expected=$'repair\naerospace:list-windows --focused --format %{window-id}|%{app-bundle-id}\naerospace:move-node-to-workspace 07\nexplicit:99:com.example.app:07\nswitch:07\naerospace:focus --window-id 99\nsave:move-node-to-workspace-07\nresponsive:move-node-to-workspace-07\nhide-bar'
actual="$(cat "$LOG_FILE")"
[[ "$actual" == "$expected" ]] || { printf 'expected:\n%s\nactual:\n%s\n' "$expected" "$actual" >&2; exit 1; }

: > "$LOG_FILE"
"$CONFIG_DIR/goto_space.sh" 3
expected=$'repair\nswitch:03\nresponsive:workspace-03\nhide-bar'
actual="$(cat "$LOG_FILE")"
[[ "$actual" == "$expected" ]]

# APP-6: the move-to-monitor chord records the window; its new workspace is
# looked up after the move.
awk '/cat > "\$WINDOW_STATE_MONITOR_MOVE_HELPER" << '\''WINDOW_STATE_MONITOR_MOVE_HELPER_EOF'\''/{in_block=1; next} /^WINDOW_STATE_MONITOR_MOVE_HELPER_EOF$/{exit} in_block{print}' \
  "$ROOT/install.sh" > "$CONFIG_DIR/move_node_to_monitor_and_save.sh"
chmod +x "$CONFIG_DIR/move_node_to_monitor_and_save.sh"
: > "$LOG_FILE"
"$CONFIG_DIR/move_node_to_monitor_and_save.sh" right
expected=$'aerospace:list-windows --focused --format %{window-id}|%{app-bundle-id}\naerospace:move-node-to-monitor right\nexplicit:99:com.example.app:\nsave:move-node-to-monitor-right\nresponsive:move-node-to-monitor-right'
actual="$(cat "$LOG_FILE")"
[[ "$actual" == "$expected" ]] || { printf 'expected:\n%s\nactual:\n%s\n' "$expected" "$actual" >&2; exit 1; }

printf 'goto_space_fake.sh: all checks passed\n'
