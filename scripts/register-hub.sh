#!/usr/bin/env bash
# Add a hub to the user registry overlay.
# Usage: register-hub.sh <name> <installer> [--repo owner/repo] [--url URL] [--description "..."] [--kind skill-hub|search-backend] [--source user]

set -euo pipefail
. "$(dirname "$0")/_lib.sh"
require_cmd jq

NAME=${1:-}; shift || true
INSTALLER=${1:-}; shift || true
[[ -n "$NAME" && -n "$INSTALLER" ]] || die "usage: register-hub.sh <name> <installer> [--repo owner/repo] [--url URL] [--description ...] [--kind skill-hub|search-backend]"

REPO=""; URL=""; DESC=""; SOURCE="user"; KIND="skill-hub"; NONINSTALL_MSG=""
while [[ $# -gt 0 ]]; do
  case $1 in
    --repo)               REPO=$2; shift 2 ;;
    --url)                URL=$2; shift 2 ;;
    --description)        DESC=$2; shift 2 ;;
    --kind)               KIND=$2; shift 2 ;;
    --noninstall-message) NONINSTALL_MSG=$2; shift 2 ;;
    --source)             SOURCE=$2; shift 2 ;;
    *) die "unknown arg: $1" ;;
  esac
done

# --- validation ---

# name slug
[[ "$NAME" =~ ^[a-z0-9][a-z0-9-]*$ ]] || die "name '$NAME' must match ^[a-z0-9][a-z0-9-]*$"

# installer enum
case "$INSTALLER" in
  npx-skills|clawhub|git-symlink) ;;
  *) die "unsupported installer '$INSTALLER' (expected: npx-skills|clawhub|git-symlink)" ;;
esac

# kind enum
case "$KIND" in
  skill-hub|search-backend) ;;
  *) die "unsupported kind '$KIND' (expected: skill-hub|search-backend)" ;;
esac

# source enum
case "$SOURCE" in
  curated|user) ;;
  *) die "unsupported source '$SOURCE' (expected: curated|user)" ;;
esac

# repo: required for skill-hub with installer that needs it; format check always
if [[ -n "$REPO" ]]; then
  [[ "$REPO" =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]] || die "repo '$REPO' must match ^owner/repo$ (got: '$REPO')"
fi
if [[ "$KIND" == "skill-hub" ]]; then
  case "$INSTALLER" in
    npx-skills|git-symlink)
      [[ -n "$REPO" ]] || die "installer '$INSTALLER' requires --repo owner/repo for skill-hub kind"
      ;;
  esac
fi

# search-backend requires noninstall message
if [[ "$KIND" == "search-backend" && -z "$NONINSTALL_MSG" ]]; then
  die "kind 'search-backend' requires --noninstall-message to explain why install is rejected"
fi

# Reject duplicate name (curated or overlay).
if hub_by_name "$NAME" >/dev/null 2>&1; then
  die "hub '$NAME' already exists in registry"
fi

if [[ "$(cfg_get '.confirmation.before_register_hub' true)" == "true" ]]; then
  printf 'About to register hub:\n'
  printf '  name:        %s\n  kind:        %s\n  installer:   %s\n  repo:        %s\n  url:         %s\n  source:      %s\n  description: %s\n' \
    "$NAME" "$KIND" "$INSTALLER" "${REPO:-—}" "${URL:-—}" "$SOURCE" "${DESC:-—}"
  confirm "Add to user registry?" || die "aborted"
fi

USER_REG=$(user_registry_path)
mkdir -p "$(dirname "$USER_REG")"
[[ -f "$USER_REG" ]] || printf '{"version":1,"hubs":[]}\n' > "$USER_REG"

new_hub=$(jq -n \
  --arg name "$NAME" --arg inst "$INSTALLER" --arg repo "$REPO" \
  --arg url "$URL" --arg desc "$DESC" --arg src "$SOURCE" \
  --arg kind "$KIND" --arg noninstall "$NONINSTALL_MSG" \
  '{
    name: $name,
    kind: $kind,
    installer: $inst,
    description: ($desc // ""),
    source: $src
  }
  + (if $repo       != "" then {repo: $repo} else {} end)
  + (if $url        != "" then {url:  $url}  else {} end)
  + (if $noninstall != "" then {noninstall_message: $noninstall} else {} end)')

tmp=$(mktemp)
jq --argjson hub "$new_hub" '.hubs += [$hub]' "$USER_REG" > "$tmp"
mv "$tmp" "$USER_REG"
info "registered hub '$NAME' in $USER_REG"
