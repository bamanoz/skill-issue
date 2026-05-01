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

    has_scope=0
    has_yes=0
    has_agent=0
    has_method=0
    for arg in "$@"; do
      case "$arg" in
        -g|--global|-p|--project) has_scope=1 ;;
        -y|--yes)                 has_yes=1 ;;
        -a|--agent|--agent=*)     has_agent=1 ;;
        --copy)                   has_method=1 ;;
      esac
    done

    defaults=()

    # Upstream find-skills recommends global, non-interactive installs without
    # forcing --agent. The Skills CLI auto-detects installed agents; callers can
    # still override with args after `--`.
    scope=$(cfg_get '.defaults.scope' 'global')
    if [[ "$has_scope" -eq 0 && "$scope" == "global" ]]; then
      defaults+=("-g")
    fi
    if [[ "$has_yes" -eq 0 ]]; then
      defaults+=("-y")
    fi

    method=$(cfg_get '.defaults.method' 'symlink')
    if [[ "$has_method" -eq 0 && "$method" == "copy" ]]; then
      defaults+=("--copy")
    fi

    if [[ "$has_agent" -eq 0 && -f "$SKILL_ISSUE_CONFIG" ]]; then
      while IFS= read -r agent; do
        [[ -n "$agent" ]] && defaults+=("-a" "$agent")
      done < <(jq -r '.defaults.target_agents[]? // empty' "$SKILL_ISSUE_CONFIG" 2>/dev/null || true)
    fi

    # npx -y answers npm's package prompt; skills -y answers the Skills CLI prompt.
    if [[ "${#defaults[@]}" -gt 0 ]]; then
      exec npx -y skills add "$repo" --skill "$SKILL" "${defaults[@]}" "$@"
    fi
    exec npx -y skills add "$repo" --skill "$SKILL" "$@"
    ;;
  *)
    die "npx-skills: unknown subcommand '$CMD' (expected: available|list|install)"
    ;;
esac
