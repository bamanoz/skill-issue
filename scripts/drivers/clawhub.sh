#!/usr/bin/env bash
# Driver: clawhub (openclaw/clawhub CLI)
# Subcommands: available, list <hub-json>, install <hub-json> <skill-slug> [extra-args...]

set -euo pipefail
. "$(dirname "$0")/../_lib.sh"

CMD=${1:-}; shift || true

ensure_cli() {
  command -v clawhub >/dev/null 2>&1 || die "clawhub CLI not on PATH. See https://clawhub.ai for install instructions."
}

case "$CMD" in
  available)
    command -v clawhub >/dev/null 2>&1 || { echo "missing clawhub CLI"; exit 1; }
    ;;
  list)
    ensure_cli
    # ClawHub uses a global catalog; ignore hub-json contents.
    clawhub explore
    ;;
  install)
    ensure_cli
    HUB_JSON=${1:?hub json required}; shift
    SLUG=${1:?slug required}; shift || true
    plan=$(resolve_target_plan "$@")
    passthrough=()
    while IFS= read -r arg; do
      passthrough+=("$arg")
    done < <(printf '%s' "$plan" | jq -r '.passthrough[]?')

    status=0
    while IFS= read -r target; do
      [[ -n "$target" ]] || continue
      mkdir -p "$target"
      workdir=$(dirname "$target")
      dir=$(basename "$target")
      clawhub --workdir "$workdir" --dir "$dir" install "$SLUG" "${passthrough[@]}" || status=$?
    done < <(printf '%s' "$plan" | jq -r '.targets[]?')
    exit "$status"
    ;;
  *)
    die "clawhub: unknown subcommand '$CMD' (expected: available|list|install)"
    ;;
esac
