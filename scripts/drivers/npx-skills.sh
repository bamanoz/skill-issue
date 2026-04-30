#!/usr/bin/env bash
# Driver: npx-skills (vercel-labs/skills CLI)
# Subcommands: available, list <hub-json>, install <hub-json> <skill> [extra-args...]

set -euo pipefail
. "$(dirname "$0")/../_lib.sh"

CMD=${1:-}; shift || true

case "$CMD" in
  available)
    command -v npx >/dev/null 2>&1 || { echo "missing npx"; exit 1; }
    ;;
  list)
    HUB_JSON=${1:?hub json required}
    repo=$(printf '%s' "$HUB_JSON" | jq -r '.repo // empty')
    [[ -n "$repo" ]] || die "npx-skills.list: hub has no .repo"
    npx -y skills add "$repo" --list
    ;;
  install)
    HUB_JSON=${1:?hub json required}; shift
    SKILL=${1:?skill name required}; shift || true
    repo=$(printf '%s' "$HUB_JSON" | jq -r '.repo // empty')
    [[ -n "$repo" ]] || die "npx-skills.install: hub has no .repo"
    # Pass remaining args (e.g. --agent claude-code, -g, -y) through to npx skills.
    exec npx -y skills add "$repo" --skill "$SKILL" "$@"
    ;;
  *)
    die "npx-skills: unknown subcommand '$CMD' (expected: available|list|install)"
    ;;
esac
