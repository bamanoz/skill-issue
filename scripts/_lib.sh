#!/usr/bin/env bash
# Common helpers for skill-issue scripts.
# Source this file: . "$(dirname "$0")/_lib.sh"

set -euo pipefail

SKILL_ISSUE_DIR="${SKILL_ISSUE_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
SKILL_ISSUE_CONFIG="${SKILL_ISSUE_CONFIG:-$HOME/.config/skill-issue/config.json}"
SKILL_ISSUE_USER_REGISTRY_DEFAULT="$HOME/.config/skill-issue/registry.json"

die()  { printf 'skill-issue: %s\n' "$*" >&2; exit 1; }
warn() { printf 'skill-issue: %s\n' "$*" >&2; }
info() { printf '%s\n' "$*" >&2; }

require_cmd() {
  command -v "$1" >/dev/null 2>&1 || die "missing required command: $1"
}

# Print path to user registry overlay (creates parent dir lazily on write).
user_registry_path() {
  if [[ -f "$SKILL_ISSUE_CONFIG" ]] && command -v jq >/dev/null 2>&1; then
    local p
    p=$(jq -r '.paths.user_registry // empty' "$SKILL_ISSUE_CONFIG" 2>/dev/null || true)
    if [[ -n "$p" ]]; then
      # expand leading ~
      printf '%s' "${p/#\~/$HOME}"
      return
    fi
  fi
  printf '%s' "$SKILL_ISSUE_USER_REGISTRY_DEFAULT"
}

# Get a config value with default. Usage: cfg_get '.confirmation.before_register_hub' 'true'
cfg_get() {
  local q=$1 default=$2
  if [[ -f "$SKILL_ISSUE_CONFIG" ]] && command -v jq >/dev/null 2>&1; then
    local v
    v=$(jq -r "$q // empty" "$SKILL_ISSUE_CONFIG" 2>/dev/null || true)
    [[ -n "$v" ]] && { printf '%s' "$v"; return; }
  fi
  printf '%s' "$default"
}

# Merge curated registry + user overlay; print combined hubs JSON array on stdout.
all_hubs_json() {
  require_cmd jq
  local curated="$SKILL_ISSUE_DIR/assets/registry.json"
  local user; user=$(user_registry_path)
  if [[ -f "$user" ]]; then
    jq -s '
      (.[0].hubs // []) as $curated
      | (.[1].hubs // []) as $user
      | ($curated + $user)
      | group_by(.name)
      | map(.[-1])
    ' "$curated" "$user"
  else
    jq '.hubs' "$curated"
  fi
}

# Look up hub by name. Prints hub JSON or empty.
hub_by_name() {
  local name=$1
  all_hubs_json | jq -e --arg n "$name" '.[] | select(.name == $n)'
}

# Confirm prompt. Returns 0 on yes, 1 on no. Always yes when stdin is not a tty.
confirm() {
  local prompt=${1:-"Proceed?"}
  if [[ ! -t 0 ]]; then
    info "$prompt [non-interactive: assuming yes]"
    return 0
  fi
  local reply
  read -r -p "$prompt [y/N] " reply
  [[ "$reply" =~ ^[Yy]$ ]]
}

driver_path() {
  local installer=$1
  local p="$SKILL_ISSUE_DIR/scripts/drivers/${installer}.sh"
  [[ -x "$p" ]] || die "driver not found or not executable: $p"
  printf '%s' "$p"
}

expand_agent_path() {
  local p=$1
  local config_home="${XDG_CONFIG_HOME:-$HOME/.config}"
  local codex_home="${CODEX_HOME:-$HOME/.codex}"
  local claude_home="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
  local vibe_home="${VIBE_HOME:-$HOME/.vibe}"
  local openclaw_home="$HOME/.openclaw"
  [[ -d "$HOME/.openclaw" ]] || openclaw_home="$HOME/.clawdbot"
  [[ -d "$openclaw_home" ]] || openclaw_home="$HOME/.moltbot"
  [[ -d "$openclaw_home" ]] || openclaw_home="$HOME/.openclaw"

  p=${p//\{home\}/$HOME}
  p=${p//\{config\}/$config_home}
  p=${p//\{cwd\}/$PWD}
  p=${p//\{codex\}/$codex_home}
  p=${p//\{claude\}/$claude_home}
  p=${p//\{vibe\}/$vibe_home}
  p=${p//\{openclaw\}/$openclaw_home}
  printf '%s' "${p/#\~/$HOME}"
}

agent_json_by_name() {
  local name=$1
  jq -e --arg n "$name" '.agents[] | select(.name == $n)' "$SKILL_ISSUE_DIR/assets/agents.json"
}

detect_installed_agents() {
  require_cmd jq
  local agent name detect_path hit
  jq -c '.agents[] | select(.name != "universal")' "$SKILL_ISSUE_DIR/assets/agents.json" \
    | while IFS= read -r agent; do
        name=$(printf '%s' "$agent" | jq -r '.name')
        hit=0
        while IFS= read -r detect_path; do
          detect_path=$(expand_agent_path "$detect_path")
          [[ -e "$detect_path" ]] && { hit=1; break; }
        done < <(printf '%s' "$agent" | jq -r '.detect_paths[]?')
        [[ "$hit" -eq 1 ]] && printf '%s\n' "$name"
      done
}

agent_target_dir() {
  local agent=$1 scope=${2:-global}
  local q
  case "$scope" in
    global) q='.global_dir' ;;
    project) q='.project_dir' ;;
    *) die "invalid target scope '$scope' (expected: global|project)" ;;
  esac
  local raw
  raw=$(agent_json_by_name "$agent" | jq -r "$q // empty")
  [[ -n "$raw" ]] || die "agent '$agent' has no $scope skills dir"
  expand_agent_path "$raw"
}

# Parse target-selection flags common to all install drivers.
# Emits JSON: {scope, agents, targets, passthrough}.
resolve_target_plan() {
  require_cmd jq
  local scope explicit_target=""
  scope=$(cfg_get '.defaults.scope' 'global')
  local -a agents passthrough
  agents=()
  passthrough=()

  if [[ -f "$SKILL_ISSUE_CONFIG" ]]; then
    while IFS= read -r agent; do
      [[ -n "$agent" ]] && agents+=("$agent")
    done < <(jq -r '.defaults.target_agents[]? // empty' "$SKILL_ISSUE_CONFIG" 2>/dev/null || true)
  fi

  while [[ $# -gt 0 ]]; do
    case "$1" in
      --target-agent|--agent|-a)
        [[ $# -ge 2 ]] || die "$1 requires an agent name"
        agents+=("$2"); shift 2 ;;
      --target-agent=*|--agent=*)
        agents+=("${1#*=}"); shift ;;
      --target)
        [[ $# -ge 2 ]] || die "--target requires a path"
        explicit_target=$2; shift 2 ;;
      --target=*)
        explicit_target=${1#*=}; shift ;;
      --scope)
        [[ $# -ge 2 ]] || die "--scope requires global|project"
        scope=$2; shift 2 ;;
      --scope=*)
        scope=${1#*=}; shift ;;
      --global|-g)
        scope=global; shift ;;
      --project|-p)
        scope=project; shift ;;
      *)
        passthrough+=("$1"); shift ;;
    esac
  done

  case "$scope" in global|project) ;; *) die "invalid target scope '$scope' (expected: global|project)" ;; esac

  if [[ -n "$explicit_target" ]]; then
    explicit_target=$(expand_agent_path "$explicit_target")
    printf '%s\n' "${passthrough[@]:-}" | jq -Rn \
      --arg scope "$scope" \
      --arg target "$explicit_target" \
      '{scope:$scope, agents:[], targets:[$target], passthrough:[inputs | select(length > 0)]}'
    return
  fi

  if [[ "${#agents[@]}" -eq 0 ]]; then
    while IFS= read -r agent; do
      [[ -n "$agent" ]] && agents+=("$agent")
    done < <(detect_installed_agents)
  fi
  if [[ "${#agents[@]}" -eq 0 ]]; then
    agents+=("universal")
  fi

  # De-dupe while preserving order, then compute target dirs.
  local -a unique targets
  unique=()
  targets=()
  local agent seen target
  for agent in "${agents[@]}"; do
    seen=0
    for existing in "${unique[@]:-}"; do
      [[ "$existing" == "$agent" ]] && { seen=1; break; }
    done
    [[ "$seen" -eq 1 ]] && continue
    agent_json_by_name "$agent" >/dev/null || die "unknown target agent '$agent'"
    unique+=("$agent")
    target=$(agent_target_dir "$agent" "$scope")
    targets+=("$target")
  done

  local agents_json targets_json passthrough_json
  agents_json=$(printf '%s\n' "${unique[@]}" | jq -Rn '[inputs | select(length > 0)]')
  targets_json=$(printf '%s\n' "${targets[@]}" | jq -Rn '[inputs | select(length > 0)]')
  passthrough_json=$(printf '%s\n' "${passthrough[@]:-}" | jq -Rn '[inputs | select(length > 0)]')
  jq -n \
    --arg scope "$scope" \
    --argjson agents "$agents_json" \
    --argjson targets "$targets_json" \
    --argjson passthrough "$passthrough_json" \
    '{scope:$scope, agents:$agents, targets:$targets, passthrough:$passthrough}'
}
