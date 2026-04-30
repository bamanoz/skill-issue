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
