#!/usr/bin/env bash
# Add a hub to the user registry overlay.
# Usage: register-hub.sh <name> <installer> [--repo owner/repo] [--url URL] [--description "..."] [--source user|auto-discovered]

set -euo pipefail
. "$(dirname "$0")/_lib.sh"
require_cmd jq

NAME=${1:-}; shift || true
INSTALLER=${1:-}; shift || true
[[ -n "$NAME" && -n "$INSTALLER" ]] || die "usage: register-hub.sh <name> <installer> [--repo owner/repo] [--url URL] [--description ...]"

REPO=""; URL=""; DESC=""; SOURCE="user"
while [[ $# -gt 0 ]]; do
  case $1 in
    --repo)        REPO=$2; shift 2 ;;
    --url)         URL=$2; shift 2 ;;
    --description) DESC=$2; shift 2 ;;
    --source)      SOURCE=$2; shift 2 ;;
    *) die "unknown arg: $1" ;;
  esac
done

# Validate installer is known.
case "$INSTALLER" in
  npx-skills|clawhub|git-symlink) ;;
  *) die "unsupported installer '$INSTALLER' (expected: npx-skills|clawhub|git-symlink)" ;;
esac

# Reject duplicate name (curated or overlay).
if hub_by_name "$NAME" >/dev/null 2>&1; then
  die "hub '$NAME' already exists in registry"
fi

if [[ "$(cfg_get '.confirmation.before_register_hub' true)" == "true" ]]; then
  printf 'About to register hub:\n'
  printf '  name:        %s\n  installer:   %s\n  repo:        %s\n  url:         %s\n  source:      %s\n  description: %s\n' \
    "$NAME" "$INSTALLER" "${REPO:-—}" "${URL:-—}" "$SOURCE" "${DESC:-—}"
  confirm "Add to user registry?" || die "aborted"
fi

USER_REG=$(user_registry_path)
mkdir -p "$(dirname "$USER_REG")"
[[ -f "$USER_REG" ]] || printf '{"version":1,"hubs":[]}\n' > "$USER_REG"

new_hub=$(jq -n \
  --arg name "$NAME" --arg inst "$INSTALLER" --arg repo "$REPO" \
  --arg url "$URL" --arg desc "$DESC" --arg src "$SOURCE" \
  '{
    name: $name,
    installer: $inst,
    description: ($desc // ""),
    source: $src
  }
  + (if $repo != "" then {repo: $repo} else {} end)
  + (if $url  != "" then {url:  $url}  else {} end)')

tmp=$(mktemp)
jq --argjson hub "$new_hub" '.hubs += [$hub]' "$USER_REG" > "$tmp"
mv "$tmp" "$USER_REG"
info "registered hub '$NAME' in $USER_REG"
