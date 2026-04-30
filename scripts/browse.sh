#!/usr/bin/env bash
# Print all known hubs (curated registry + user overlay).
# Usage: browse.sh [--json | --installer <name> | --tag <tag>]

set -euo pipefail
. "$(dirname "$0")/_lib.sh"
require_cmd jq

FORMAT=text
FILTER='.'
while [[ $# -gt 0 ]]; do
  case $1 in
    --json) FORMAT=json; shift ;;
    --installer) FILTER="map(select(.installer == \"$2\"))"; shift 2 ;;
    --tag)       FILTER="map(select((.tags // []) | index(\"$2\")))"; shift 2 ;;
    -h|--help)
      cat <<EOF
Usage: browse.sh [--json] [--installer <name>] [--tag <tag>]
List skill hubs from the curated registry plus user overlay.
EOF
      exit 0 ;;
    *) die "unknown arg: $1" ;;
  esac
done

hubs=$(all_hubs_json | jq "$FILTER")

if [[ "$FORMAT" == json ]]; then
  printf '%s\n' "$hubs"
  exit 0
fi

count=$(printf '%s' "$hubs" | jq 'length')
printf 'skill-issue: %s hub(s)\n\n' "$count"
printf '%s' "$hubs" | jq -r '
  .[] |
  "• \(.name)  [\(.installer)\(if .source != "curated" then ", \(.source)" else "" end)]\n  \(.description)\n  \(.url // .repo // .catalog_api // "")\n"
'
