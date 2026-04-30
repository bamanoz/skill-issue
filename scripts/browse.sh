#!/usr/bin/env bash
# Print all known hubs (curated registry + user overlay).
# Usage: browse.sh [--json | --installer <name> | --tag <tag> | --kind <kind>]
#
# Filters compose: --installer X --tag Y --kind Z all apply.
# Each hub line shows readiness: [<installer> · ready] or [<installer> · needs <cli>].

set -euo pipefail
. "$(dirname "$0")/_lib.sh"
require_cmd jq

FORMAT=text
INSTALLER=""
TAG=""
KIND=""
while [[ $# -gt 0 ]]; do
  case $1 in
    --json)      FORMAT=json; shift ;;
    --installer) INSTALLER=$2; shift 2 ;;
    --tag)       TAG=$2; shift 2 ;;
    --kind)      KIND=$2; shift 2 ;;
    -h|--help)
      cat <<EOF
Usage: browse.sh [--json] [--installer <name>] [--tag <tag>] [--kind <kind>]
List skill hubs from the curated registry plus user overlay.
Filters compose (logical AND).
EOF
      exit 0 ;;
    *) die "unknown arg: $1" ;;
  esac
done

# Compose filter safely with --arg.
hubs=$(all_hubs_json | jq \
  --arg installer "$INSTALLER" \
  --arg tag       "$TAG" \
  --arg kind      "$KIND" \
  '
    map(select(
      ($installer == "" or .installer == $installer) and
      ($tag       == "" or ((.tags // []) | index($tag))) and
      ($kind      == "" or ((.kind // "skill-hub") == $kind))
    ))
  ')

if [[ "$FORMAT" == json ]]; then
  printf '%s\n' "$hubs"
  exit 0
fi

count=$(printf '%s' "$hubs" | jq 'length')
printf 'skill-issue: %s hub(s)\n\n' "$count"

# Iterate one hub at a time so we can probe driver readiness.
printf '%s' "$hubs" | jq -c '.[]' | while IFS= read -r hub; do
  name=$(printf '%s' "$hub"      | jq -r '.name')
  installer=$(printf '%s' "$hub" | jq -r '.installer')
  kind=$(printf '%s' "$hub"      | jq -r '.kind // "skill-hub"')
  source=$(printf '%s' "$hub"    | jq -r '.source')
  desc=$(printf '%s' "$hub"      | jq -r '.description // ""')
  link=$(printf '%s' "$hub"      | jq -r '.url // .repo // .catalog_api // ""')

  driver=$(driver_path "$installer" 2>/dev/null || true)
  status="unknown"
  if [[ -n "$driver" && -x "$driver" ]]; then
    if "$driver" available >/dev/null 2>&1; then
      status="ready"
    else
      cli=$(printf '%s' "$hub" | jq -r '
        .requires_cli
        | if type == "object" then .name
          elif type == "string" then .
          else "" end')
      status="needs ${cli:-$installer}"
    fi
  else
    status="no driver"
  fi

  meta="$installer · $status"
  [[ "$kind"   != "skill-hub" ]] && meta="$meta · $kind"
  [[ "$source" != "curated"   ]] && meta="$meta · $source"

  printf '• %s  [%s]\n  %s\n  %s\n\n' "$name" "$meta" "$desc" "$link"
done
