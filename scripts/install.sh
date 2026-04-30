#!/usr/bin/env bash
# Install a skill from a hub.
#
# Usage:
#   install.sh <hub-name> <skill> [-- driver-args...]
#   install.sh <owner/repo> <skill> [-- driver-args...]   # auto-resolves to npx-skills hub
#   install.sh --list <hub-name|owner/repo>
#
# When the first arg looks like 'owner/repo' and isn't in the registry, the
# script prints a one-shot summary the agent should narrate to the user, then
# proceeds with an ephemeral hub (no registration). To persist it, the agent
# should call register-hub.sh after the user confirms.

set -euo pipefail
. "$(dirname "$0")/_lib.sh"
require_cmd jq

LIST_MODE=0
if [[ "${1:-}" == "--list" ]]; then
  LIST_MODE=1; shift
fi

HUB=${1:-}
[[ -n "$HUB" ]] || die "usage: install.sh <hub-name|owner/repo> <skill> [-- driver-args...]"
shift || true

# Resolve hub: registry first, then owner/repo shortcut.
hub_json=""
if hub_json=$(hub_by_name "$HUB" 2>/dev/null); then
  :
elif [[ "$HUB" == */* && "$HUB" != *' '* ]]; then
  # Looks like owner/repo. Build an ephemeral hub object and notify.
  derived_name=$(printf '%s' "$HUB" | tr '/' '-' | tr '[:upper:]' '[:lower:]')
  hub_json=$(jq -n --arg name "$derived_name" --arg repo "$HUB" '{
    name: $name,
    installer: "npx-skills",
    repo: $repo,
    description: "(ephemeral, not in registry)",
    source: "ephemeral"
  }')
  cat >&2 <<EOF
[notice] Hub '$HUB' is not in your registry.
         Treating it as an ephemeral npx-skills hub for this command.
         To remember it for next time:
           scripts/register-hub.sh $derived_name npx-skills --repo $HUB
EOF
else
  die "unknown hub '$HUB'. Run scripts/browse.sh to list known hubs, or pass an owner/repo shortcut."
fi

installer=$(printf '%s' "$hub_json" | jq -r '.installer')
driver=$(driver_path "$installer")

if ! "$driver" available >/dev/null 2>&1; then
  installer=$(printf '%s' "$hub_json" | jq -r '.installer')
  cli_name=$(printf '%s' "$hub_json"  | jq -r '
    .requires_cli
    | if type == "object" then .name
      elif type == "string" then .
      else empty end // empty')
  cli_hint=$(printf '%s' "$hub_json"  | jq -r '
    .requires_cli
    | if type == "object" then (.install_hint // "")
      else "" end')
  cat >&2 <<EOF
[error] Driver '$installer' is not available on this system.
        Hub '$HUB' needs the '${cli_name:-$installer}' CLI on your PATH.
${cli_hint:+        $cli_hint
}        Install it, then retry your command.
EOF
  exit 127
fi

if [[ "$LIST_MODE" -eq 1 ]]; then
  exec "$driver" list "$hub_json"
fi

SKILL=${1:-}
[[ -n "$SKILL" ]] || die "usage: install.sh <hub-name|owner/repo> <skill> [-- driver-args...]"
shift || true
[[ "${1:-}" == "--" ]] && shift

if [[ "$(cfg_get '.confirmation.before_install_skill' false)" == "true" ]]; then
  confirm "Install skill '$SKILL' from hub '$HUB' via $installer?" || die "aborted"
fi

exec "$driver" install "$hub_json" "$SKILL" "$@"
