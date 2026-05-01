# skill-issue — reference

## Concepts

- **Hub** — a source/catalog of skills. Identified by a unique `name` slug. Has a `kind` and an `installer` that points to a driver.
- **Hub kind** — `skill-hub` entries can list/install skills. `search-backend` entries are searchable catalogs, not directly installable.
- **Driver** — bash script under `scripts/drivers/<installer>.sh` that knows how to talk to one installation backend (e.g. `npx skills`, `clawhub`, raw `git`).
- **Curated registry** — `assets/registry.json` in this skill. Ships with built-in hubs.
- **User overlay** — `~/.config/skill-issue/registry.json` (path overridable via config). Merged on top of curated by `name`; user entries win on conflict.
- **Provenance** (`source` field): `curated` | `user`. `ephemeral` appears only at runtime for `install.sh owner/repo ...` and is not persisted.

## Config

Path: `~/.config/skill-issue/config.json` (override with `SKILL_ISSUE_CONFIG`).

```jsonc
{
  "confirmation": {
    "before_register_hub": true,    // ask before adding a hub via register-hub.sh
    "before_install_skill": false
  },
  "defaults": {
    "target_agents": [],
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

## Registry fields

| Field | Required | Meaning |
|---|---:|---|
| `name` | yes | Unique lowercase slug used in CLI commands. Pattern: `^[a-z0-9][a-z0-9-]*$`. |
| `kind` | no | `skill-hub` (default) or `search-backend`. |
| `installer` | yes | Driver under `scripts/drivers/`: `npx-skills`, `clawhub`, or `git-symlink`. |
| `repo` | conditional | GitHub `owner/repo`. Required for `skill-hub` entries using `npx-skills` or `git-symlink`. |
| `url` | no | Human-facing page for the hub. |
| `catalog_api` | no | Search/catalog API URL if the hub provides one. |
| `sitemap` | no | Sitemap URL if useful for discovery. |
| `description` | yes | Short display text for `browse.sh`. |
| `tags` | no | Array used by `browse.sh --tag`. |
| `source` | yes | `curated` or `user`. |
| `noninstall_message` | conditional | Required for `search-backend`; shown by `install.sh` before exit 65. |
| `requires_cli` | no | String or `{name, install_hint}` used in missing-CLI errors/readiness. |
| `installer_args` | no | Reserved driver-specific data. |

## Exit codes

| Script | Exit | Meaning | Agent action |
|---|---:|---|---|
| `scripts/install.sh` | 0 | List/install succeeded. | Report result normally. |
| `scripts/install.sh` | 1 | Bad usage, unknown hub, driver/runtime failure. | Show the error and ask for the missing/ambiguous input if applicable. |
| `scripts/install.sh` | 65 | Hub is `kind: search-backend` and cannot be installed from directly. | Use `scripts/find.sh <query>`, then install from the actual `owner/repo` hub. |
| `scripts/install.sh` | 127 | Required driver CLI is missing. | Tell the user which CLI is missing and use the install hint; do not silently fallback. |
| `scripts/find.sh` | 0 | Search completed, possibly with skipped/unreachable sections. | Mention skipped/unreachable sections when relevant; continue with available results. |
| `scripts/browse.sh` | 0 | Hubs listed. | Use readiness badges to explain missing CLIs. |
| `scripts/browse.sh` | 1 | Bad usage or invalid registry/config. | Surface the error. |
| `scripts/register-hub.sh` | 0 | Hub added to user overlay. | Confirm path/name to user. |
| `scripts/register-hub.sh` | 1 | Validation failed, duplicate hub, or user aborted. | Explain validation/duplicate/abort; do not write partial data. |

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
- `npx-skills` defaults to upstream `find-skills` behavior: global, non-interactive install (`-g -y`) without forcing `--agent`, letting `npx skills` auto-detect installed agents.
- Use `scripts/install.sh <hub> <skill> -- -a <agent>` only when the user explicitly names a target agent. Supported agent names and paths are owned by the upstream Skills CLI (`npx skills`).
- To force agent targets globally, set `defaults.target_agents` in `~/.config/skill-issue/config.json`; otherwise leave it empty for agent-neutral behavior.
- `git-symlink` is intentionally simpler and defaults to `~/.agents/skills`. Override with `SKILL_ISSUE_TARGET=/path/to/skills` when using it for a specific agent.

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
