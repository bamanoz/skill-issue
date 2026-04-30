#!/usr/bin/env bash
# Driver: git-symlink (fallback for hubs without a CLI installer)
# Clones hub.repo into ~/.local/share/skill-issue/hubs/<name>/, then symlinks
# the chosen skill subdir into ~/.agents/skills/.
# Subcommands: available, list <hub-json>, install <hub-json> <skill> [--target=path]

set -euo pipefail
. "$(dirname "$0")/../_lib.sh"

CMD=${1:-}; shift || true

hub_clone_root() {
  local p
  p=$(cfg_get '.paths.hub_clones' "$HOME/.local/share/skill-issue/hubs")
  printf '%s' "${p/#\~/$HOME}"
}

target_root() {
  printf '%s' "${SKILL_ISSUE_TARGET:-$HOME/.agents/skills}"
}

ensure_clone() {
  local repo=$1 name=$2
  local root; root=$(hub_clone_root)
  local dest="$root/$name"
  if [[ -d "$dest/.git" ]]; then
    git -C "$dest" pull --ff-only --quiet || warn "git pull failed for $dest"
  else
    mkdir -p "$root"
    require_cmd git
    git clone --depth 1 --quiet "https://github.com/${repo}.git" "$dest"
  fi
  printf '%s' "$dest"
}

find_skill_dir() {
  # Search likely layouts inside a cloned hub.
  local root=$1 skill=$2
  for cand in "$root/$skill" "$root/skills/$skill" "$root/.agents/skills/$skill" "$root/.claude/skills/$skill"; do
    [[ -f "$cand/SKILL.md" ]] && { printf '%s' "$cand"; return; }
  done
  # fall back to recursive search
  local hit
  hit=$(find "$root" -maxdepth 4 -type d -name "$skill" -print -quit 2>/dev/null || true)
  [[ -n "$hit" && -f "$hit/SKILL.md" ]] && { printf '%s' "$hit"; return; }
  return 1
}

case "$CMD" in
  available)
    command -v git >/dev/null 2>&1 || { echo "missing git"; exit 1; }
    ;;
  list)
    HUB_JSON=${1:?hub json required}
    repo=$(printf '%s' "$HUB_JSON" | jq -r '.repo // empty')
    name=$(printf '%s' "$HUB_JSON" | jq -r '.name')
    [[ -n "$repo" ]] || die "git-symlink.list: hub has no .repo"
    root=$(ensure_clone "$repo" "$name")
    find "$root" -maxdepth 4 -name SKILL.md -print 2>/dev/null \
      | while read -r f; do
          dir=$(dirname "$f")
          base=$(basename "$dir")
          desc=$(awk '/^description:/{sub(/^description:[[:space:]]*/,""); print; exit}' "$f")
          printf '  %-40s  %s\n' "$base" "$desc"
        done
    ;;
  install)
    HUB_JSON=${1:?hub json required}; shift
    SKILL=${1:?skill name required}; shift || true
    repo=$(printf '%s' "$HUB_JSON" | jq -r '.repo // empty')
    name=$(printf '%s' "$HUB_JSON" | jq -r '.name')
    [[ -n "$repo" ]] || die "git-symlink.install: hub has no .repo"
    root=$(ensure_clone "$repo" "$name")
    src=$(find_skill_dir "$root" "$SKILL") || die "skill '$SKILL' not found in $root"
    dest_root=$(target_root)
    mkdir -p "$dest_root"
    dest="$dest_root/$SKILL"
    if [[ -e "$dest" || -L "$dest" ]]; then
      warn "$dest already exists; removing"
      rm -rf "$dest"
    fi
    ln -s "$src" "$dest"
    info "linked $dest -> $src"
    ;;
  *)
    die "git-symlink: unknown subcommand '$CMD' (expected: available|list|install)"
    ;;
esac
