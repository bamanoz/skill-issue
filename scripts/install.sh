#!/usr/bin/env bash
# Install a skill from a hub.
#
# Usage:
#   install.sh <hub-name> <skill> [-- driver-args...]
#   install.sh <owner/repo> <skill> [-- driver-args...]   # auto-resolves to npx-skills hub
#   install.sh --list <hub-name|owner/repo>
#
# Exit codes:
#   0    success
#   1    generic failure / bad usage
#   65   hub is a search-backend (not directly installable)
#   127  required driver CLI is missing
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
    kind: "skill-hub",
    installer: "npx-skills",
    repo: $repo,
    description: "(ephemeral, not in registry)",
    source: "ephemeral"
  }')
  if [[ "$LIST_MODE" -eq 1 ]]; then
    cat >&2 <<EOF
[notice] Hub '$HUB' is not in your registry.
         Listing skills directly from the repo via npx-skills.
EOF
  else
    cat >&2 <<EOF
[notice] Hub '$HUB' is not in your registry.
         Treating it as an ephemeral npx-skills hub for this command.
         To remember it for next time:
           scripts/register-hub.sh $derived_name npx-skills --repo $HUB
EOF
  fi
else
  die "unknown hub '$HUB'. Run scripts/browse.sh to list known hubs, or pass an owner/repo shortcut."
fi

# Reject install attempts against search-backend hubs (listing is fine because
# search backends don't have a meaningful 'list' anyway; we still let drivers
# decide). We block before reaching the driver to give a clear, hub-specific
# message.
kind=$(printf '%s' "$hub_json" | jq -r '.kind // "skill-hub"')
if [[ "$kind" == "search-backend" && "$LIST_MODE" -eq 0 ]]; then
  msg=$(printf '%s' "$hub_json" | jq -r '.noninstall_message // "This hub is a search backend; install is not supported. Use scripts/find.sh to discover skills, then install them from their actual hubs."')
  printf '[error] Hub %q is a search backend, not a skill hub.\n        %s\n' "$HUB" "$msg" >&2
  exit 65
fi

installer=$(printf '%s' "$hub_json" | jq -r '.installer')
driver=$(driver_path "$installer")

if ! "$driver" available >/dev/null 2>&1; then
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
