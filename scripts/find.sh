#!/usr/bin/env bash
# Search for skills across known catalogs.
# Usage: find.sh <query> [--json]
#
# Output sections (text mode):
#   1. matching skills from skills.sh
#   2. matching skills from clawhub (if CLI installed)
#   3. NEW HUBS spotted (skills.sh sources not yet in our registry) — for the
#      agent to optionally surface to the user
#
# In --json mode emits a single object: { query, results: [...], new_hubs: [...] }

set -euo pipefail
. "$(dirname "$0")/_lib.sh"
require_cmd jq
require_cmd curl

QUERY=""
FORMAT=text
while [[ $# -gt 0 ]]; do
  case $1 in
    --json) FORMAT=json; shift ;;
    -h|--help) echo "usage: find.sh <query> [--json]"; exit 0 ;;
    *) QUERY=$1; shift ;;
  esac
done
[[ -n "$QUERY" ]] || die "usage: find.sh <query> [--json]"

# --- skills.sh ---
sh_json='{"skills":[]}'
sh_status=ok
if ! sh_json=$(curl -fsS --get --data-urlencode "q=$QUERY" https://skills.sh/api/search 2>/dev/null); then
  sh_json='{"skills":[]}'
  sh_status=unreachable
  warn "skills.sh: request failed (network or DNS error)"
fi
# Defensive: if response isn't JSON with .skills, treat as bad payload.
if ! printf '%s' "$sh_json" | jq -e '.skills' >/dev/null 2>&1; then
  sh_json='{"skills":[]}'
  [[ "$sh_status" == ok ]] && sh_status=bad-payload
  warn "skills.sh: response was not the expected JSON shape"
fi

# Build set of known repos (from registry) for deduping new-hub candidates.
known_repos=$(all_hubs_json | jq -r '.[].repo // empty' | sort -u)

# Group skills.sh hits by source repo, count hits per source.
new_hubs=$(printf '%s' "$sh_json" \
  | jq --arg known "$known_repos" '
      .skills // []
      | group_by(.source)
      | map({
          repo: .[0].source,
          hits: length,
          top_skill: (.[0].skillId),
          top_installs: (.[0].installs // 0)
        })
      | map(select(.repo as $r | ($known | split("\n")) | index($r) | not))
      | sort_by(-.hits, -.top_installs)
    ')

if [[ "$FORMAT" == json ]]; then
  jq -n --arg q "$QUERY" --arg sh_status "$sh_status" --argjson sh "$sh_json" --argjson new "$new_hubs" '{
    query: $q,
    skills_sh_status: $sh_status,
    skills_sh: ($sh.skills // []),
    new_hubs: $new
  }'
  exit 0
fi

printf '== skills.sh ==\n'
if [[ "$sh_status" != ok ]]; then
  printf '  (%s — check connection or try again later)\n' "$sh_status"
else
  printf '%s' "$sh_json" | jq -r '.skills[]? | "  • \(.source)/\(.skillId)   (\(.installs // 0) installs)"' \
    | head -20
  total=$(printf '%s' "$sh_json" | jq '.skills | length')
  [[ "$total" -gt 20 ]] && printf '  … and %d more\n' "$((total - 20))"
  [[ "$total" -eq 0 ]] && printf '  (no matches)\n'
fi

if command -v clawhub >/dev/null 2>&1; then
  printf '\n== clawhub ==\n'
  clawhub search "$QUERY" 2>/dev/null || warn "clawhub search failed"
else
  printf '\n== clawhub ==\n  (clawhub CLI not installed — skipping. See https://clawhub.ai to enable.)\n'
fi

# --- new hubs section (the agent should narrate this naturally) ---
new_count=$(printf '%s' "$new_hubs" | jq 'length')
if [[ "$new_count" -gt 0 ]]; then
  printf '\n== NEW HUBS (not yet in your registry) ==\n'
  printf '%s' "$new_hubs" | jq -r '.[] | "  • \(.repo)   (\(.hits) matching skill\(if .hits == 1 then "" else "s" end), top: \(.top_skill) — \(.top_installs) installs)"' \
    | head -10
  if [[ "$new_count" -gt 10 ]]; then
    printf '  … and %d more\n' "$((new_count - 10))"
  fi
  cat <<'EOF'

(These are GitHub repos publishing skills via skills.sh. To add one:
   scripts/register-hub.sh <name> npx-skills --repo <owner/repo>
 — or just install directly:  scripts/install.sh <owner/repo> <skill>)
EOF
fi
