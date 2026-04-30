# skill-issue — reference

## Concepts

- **Hub** — a source/catalog of skills. Identified by a unique `name` slug. Has an `installer` that points to a driver.
- **Driver** — bash script under `scripts/drivers/<installer>.sh` that knows how to talk to one installation backend (e.g. `npx skills`, `clawhub`, raw `git`).
- **Curated registry** — `assets/registry.json` in this skill. Ships with built-in hubs.
- **User overlay** — `~/.config/skill-issue/registry.json` (path overridable via config). Merged on top of curated by `name`; user entries win on conflict.
- **Provenance** (`source` field): `curated` | `user` | `auto-discovered`.

## Config

Path: `~/.config/skill-issue/config.json` (override with `SKILL_ISSUE_CONFIG`).

```jsonc
{
  "confirmation": {
    "before_register_hub": true,    // ask before adding a hub via register-hub.sh
    "before_install_skill": false,
    "before_uninstall_skill": true
  },
  "defaults": {
    "target_agents": ["claude-code", "opencode"],
    "method": "symlink",
    "scope": "global"
  },
  "paths": {
    "user_registry": "~/.config/skill-issue/registry.json",
    "hub_clones":    "~/.local/share/skill-issue/hubs"
  }
}
```

`cfg_get` in `_lib.sh` reads with sensible defaults — config file is optional.

## Discovery model

There is **no scheduled or background discovery**. Two natural moments surface new hubs to the agent:

1. **`find.sh <query>`** prints a `== NEW HUBS ==` section listing `owner/repo` sources from `skills.sh/api/search` that aren't in the user's registry. The agent should narrate this to the user in plain language and offer to add or directly install.
2. **`install.sh owner/repo <skill>`** treats the unknown hub as ephemeral, prints a `[notice]`, and proceeds. The agent should tell the user the hub wasn't registered and offer `register-hub.sh` as a follow-up.

The agent's job: notice these moments and ask the user, not to scan or auto-register.

## Driver contract

Each `scripts/drivers/<installer>.sh` accepts these subcommands:

| Subcommand | Args | Purpose |
|---|---|---|
| `available` | — | exit 0 if the underlying CLI is installed and usable; non-zero otherwise. Should be cheap. |
| `list` | `<hub-json>` | print the skills available in the given hub (one per line, free-form). |
| `install` | `<hub-json> <skill> [extra...]` | install the skill. `extra` args are forwarded from `install.sh ... -- <here>`. |

`<hub-json>` is the full hub object from the merged registry, passed as a single JSON string argument. Drivers parse it with `jq`.

## Adding a new driver

1. Create `scripts/drivers/myinstaller.sh`, implement the three subcommands.
2. `chmod +x` it.
3. Add `myinstaller` to the `installer` enum in `references/registry.schema.json`.
4. Update validation in `scripts/register-hub.sh` (the `case "$INSTALLER"` block).

## Environment variables

| Var | Purpose |
|---|---|
| `SKILL_ISSUE_DIR` | Override skill root (auto-detected from script path). |
| `SKILL_ISSUE_CONFIG` | Override config file path. |
| `SKILL_ISSUE_TARGET` | (git-symlink driver) override link target dir; default `~/.agents/skills`. |

## Troubleshooting

**`unknown hub 'foo'`** — `scripts/browse.sh` to see what's known. If it's a new hub, `register-hub.sh` first.

**`driver 'clawhub' is not available`** — install the CLI: see https://clawhub.ai. After install, retry.

**`npx skills` fails with "no skills found"** — the hub repo doesn't have `SKILL.md` files where the CLI looks; try the `git-symlink` driver instead by changing the hub's `installer` in the user overlay.

**Stale clone in `git-symlink`** — `rm -rf ~/.local/share/skill-issue/hubs/<hub>` and re-run install; it'll re-clone fresh.

**Path with `~`** — config paths support `~/...`; expansion happens in `_lib.sh` (`${var/#\~/$HOME}`).

## Compatibility notes

- ClawHub uses GitHub OAuth for publishing; `clawhub install` works without login but `clawhub sync` (telemetry) needs it.
- `npx skills` auto-detects which agents are installed and prompts. Pass `-a <agent>` and `-y` for non-interactive.
- For OpenCode, the global skill path is `~/.config/opencode/skills/`. Pass `-a opencode -g` to `npx skills`.
- For Claude Code, the path is `~/.claude/skills/`. Pass `-a claude-code -g`.

## Curated hubs (assets/registry.json)

Verified live as of skill creation:

| Name | Installer | Source |
|---|---|---|
| `anthropic-skills` | npx-skills | `anthropics/skills` |
| `vercel-agent-skills` | npx-skills | `vercel-labs/agent-skills` |
| `superpowers` | npx-skills | `obra/superpowers` |
| `mattpocock-skills` | npx-skills | `mattpocock/skills` |
| `clawhub` | clawhub | https://clawhub.ai |
| `skills-sh` | npx-skills | https://skills.sh (catalog) |
