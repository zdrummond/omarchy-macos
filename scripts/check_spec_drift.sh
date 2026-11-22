#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'EOF'
usage: scripts/check_spec_drift.sh [--cached]

Fails when likely behavior-changing diffs are present without a matching
SPEC.md update. Use --cached to inspect staged changes before commit.
EOF
}

cached=0
case "${1:-}" in
  "")
    ;;
  --cached)
    cached=1
    ;;
  -h|--help)
    usage
    exit 0
    ;;
  *)
    usage >&2
    exit 2
    ;;
esac

cd "$(git rev-parse --show-toplevel)"

# Requirement IDs (SPEC.md "**PREFIX-n Title.**") must be unique, and every ID
# cited in the docs or tests must be defined (or listed as retired) there.
defined_ids="$(grep -oE '^\*\*[A-Z]+-[0-9]+ ' SPEC.md | tr -d '* ' | sort)"
duplicate_ids="$(uniq -d <<< "$defined_ids")"
if [ -n "$duplicate_ids" ]; then
  printf 'SPEC.md defines these requirement IDs more than once:\n%s\n' "$duplicate_ids" >&2
  exit 1
fi
id_prefixes="$(sed -E 's/-[0-9]+$//' <<< "$defined_ids" | sort -u | paste -sd'|' -)"
if [ -n "$id_prefixes" ]; then
  cited_ids="$(grep -ohE "\\b($id_prefixes)-[0-9]+\\b" \
    SPEC.md AGENTS.md README.md SHORTCUTS.md docs/*.md docs/*/*.md tests/*.sh 2>/dev/null | sort -u || true)"
  undefined_ids="$(comm -13 <(printf '%s\n' "$defined_ids") <(printf '%s\n' "$cited_ids") | sed '/^$/d')"
  if [ -n "$undefined_ids" ]; then
    printf 'These requirement IDs are cited but not defined in SPEC.md:\n%s\n' "$undefined_ids" >&2
    exit 1
  fi
fi

if [ "$cached" -eq 1 ]; then
  changed_files="$(git diff --cached --name-only)"
else
  changed_files="$(git diff --name-only)"
fi
[ -n "$changed_files" ] || exit 0

if grep -qx 'SPEC.md' <<< "$changed_files"; then
  exit 0
fi

behavior_files_regex='^(install\.sh|omarchy\.sh|README\.md|tests/.*\.sh)$'
behavior_terms_regex='(window_state|restore|startup|workspace|aerospace|skhd|sketchybar|LaunchAgent|keybinding|save-window-state|restore-window-state|guard)'

behavior_files="$(grep -E "$behavior_files_regex" <<< "$changed_files" || true)"
[ -n "$behavior_files" ] || exit 0

if [ "$cached" -eq 1 ]; then
  diff_text="$(git diff --cached -- $behavior_files)"
else
  diff_text="$(git diff -- $behavior_files)"
fi
if grep -Eiq "$behavior_terms_regex" <<< "$diff_text"; then
  cat >&2 <<'EOF'
SPEC.md may need an update.

This diff touches restore/save/workspace/keybinding/service behavior, but
SPEC.md is not changed. Review SPEC.md before proceeding. If the spec is still
correct, mention that explicitly in the commit or final response.
EOF
  exit 1
fi
