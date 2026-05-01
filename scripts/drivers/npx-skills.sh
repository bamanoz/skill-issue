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

    plan=$(resolve_target_plan "$@")
    scope=$(printf '%s' "$plan" | jq -r '.scope')

    has_yes=0
    has_method=0
    passthrough=()
    while IFS= read -r arg; do
      passthrough+=("$arg")
      case "$arg" in
        -y|--yes)                 has_yes=1 ;;
        --copy)                   has_method=1 ;;
      esac
    done < <(printf '%s' "$plan" | jq -r '.passthrough[]?')

    defaults=()

    if [[ "$scope" == "global" ]]; then
      defaults+=("-g")
    else
      defaults+=("-p")
    fi
    if [[ "$has_yes" -eq 0 ]]; then
      defaults+=("-y")
    fi

    method=$(cfg_get '.defaults.method' 'symlink')
    if [[ "$has_method" -eq 0 && "$method" == "copy" ]]; then
      defaults+=("--copy")
    fi

    while IFS= read -r agent; do
      [[ -n "$agent" ]] || continue
      npx_agent=$(agent_json_by_name "$agent" | jq -r '.npx_agent // .name')
      defaults+=("-a" "$npx_agent")
    done < <(printf '%s' "$plan" | jq -r '.agents[]?')

    # npx -y answers npm's package prompt; skills -y answers the Skills CLI prompt.
    if [[ "${#passthrough[@]}" -gt 0 ]]; then
      exec npx -y skills add "$repo" --skill "$SKILL" "${defaults[@]}" "${passthrough[@]}"
    fi
    exec npx -y skills add "$repo" --skill "$SKILL" "${defaults[@]}"
    ;;
  *)
    die "npx-skills: unknown subcommand '$CMD' (expected: available|list|install)"
    ;;
esac
