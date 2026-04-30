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
    exec clawhub install "$SLUG" "$@"
    ;;
  *)
    die "clawhub: unknown subcommand '$CMD' (expected: available|list|install)"
    ;;
esac
