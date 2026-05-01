---
name: skill-issue
description: Browse, install, and discover agent skills from multiple hubs (skills.sh, ClawHub, raw GitHub repos). Use when the user wants to install a skill, list available skill hubs, search for skills by topic or keyword, or add a new skill source.
---

# skill-issue

Meta-skill: a registry of skill hubs plus a thin driver layer that delegates installation to the right CLI per hub.

## Quick start

```bash
scripts/browse.sh                          # list known hubs
scripts/install.sh --list <hub>            # see skills inside a hub
scripts/install.sh <hub> <skill>           # install (forward driver args after `--`)
scripts/install.sh <owner/repo> <skill>    # install from any GitHub hub (ephemeral)
scripts/find.sh <query>                    # search skills.sh + clawhub
```

Requires `jq`, `curl`. Per-hub: `npx` (npx-skills), `clawhub` CLI (ClawHub), `git` (git-symlink).

## Workflows

### 1. Install a skill

User names a hub + skill → run `install.sh`. All drivers use the same target resolver. By default it installs globally and auto-detects installed agents from `assets/agents.json`; pass explicit target flags after `--` when the user names a target agent or path:
```bash
scripts/install.sh anthropic-skills pdf
scripts/install.sh anthropic-skills pdf -- --target-agent claude-code
scripts/install.sh clawhub tdd -- --target-agent tabula
scripts/install.sh some-git-hub skill -- --target ~/.agents/skills
```

Target flags understood by every install driver: `--target-agent <agent>` (alias `--agent`/`-a`), `--target <path>`, `--scope global|project`, `--global`, `--project`. Driver-specific flags still pass through after target flags.

If the user gives `owner/repo` instead of a registered hub name, `install.sh` accepts it as **ephemeral** (one-shot, not persisted) and prints a `[notice]` to stderr. **Tell the user** the hub isn't in their registry and offer `register-hub.sh` as a follow-up if they want to keep it.

### 2. Find a skill

Run `scripts/find.sh <query>`. Output has up to three sections; the third is `== NEW HUBS ==` — repos that surfaced from `skills.sh/api/search` but aren't in the user's registry.

When that section is non-empty, **mention it naturally**:

> Found 12 skills matching "tdd". Worth noting: three hubs aren't in your registry yet — `affaan-m/everything-claude-code` has 4 matches alone. Want me to add any of them?

On confirmation: `register-hub.sh`. If the user just wants a single skill from one of those repos, use the `owner/repo` form of `install.sh` (workflow 1).

### 3. Add a hub manually

```bash
scripts/register-hub.sh <name> <installer> --repo <owner/repo> --description "..."
```

`<installer>` ∈ `npx-skills | clawhub | git-symlink`. Confirms by default; writes to user overlay at `~/.config/skill-issue/registry.json`.

## When a hub's CLI is missing

Each hub declares its `installer`. Some installers need an external CLI on PATH:

- `npx-skills` → `npx` (almost always present with Node)
- `clawhub` → `clawhub` CLI ([install](https://clawhub.ai))
- `git-symlink` → `git`

If the user asks to install/list from a hub whose CLI isn't available, `install.sh` exits **127** with:
```
[error] Driver 'clawhub' is not available on this system.
        Hub 'clawhub' needs the 'clawhub' CLI on your PATH.
        See https://clawhub.ai or https://github.com/openclaw/clawhub for install instructions.
```

When you see this, **don't try to work around it silently**. Tell the user the CLI is missing, point at the install hint from the error, and ask whether they want to install it. Don't fall back to a different hub unless the user agrees.

`find.sh` is more lenient: if `clawhub` isn't installed, it prints `(clawhub CLI not installed — skipping)` for that section and continues with `skills.sh` results. Mention this to the user when relevant — they may want broader results once they install the missing CLI.

## When to bypass the dispatcher

The driver layer covers `list` and `install` only. For everything else — fuzzy search, updates, removal, inspection, publishing, login — **call the hub CLI directly**. The wrappers add no value there and would only get in the way.

Per-hub CLIs:

| Installer | Direct CLI | Examples (call yourself) | Docs |
|---|---|---|---|
| `npx-skills` | `npx skills <subcommand>` | `find`, `list`, `update`, `remove`, `init` | https://github.com/vercel-labs/skills |
| `clawhub` | `clawhub <subcommand>` | `search`, `explore`, `inspect`, `update`, `uninstall`, `login`, `publish`, `sync` | https://clawhub.ai |
| `git-symlink` | `git` + filesystem | the clone lives in `~/.local/share/skill-issue/hubs/<hub>/`; symlinks go to the shared target resolver's directories | — |

Rule of thumb: use `scripts/install.sh` when you'd otherwise need to look up which CLI handles a given hub. Use the CLI directly when you already know the operation has nothing to do with hub selection.

If you see exit code **65**, the hub is a search backend (e.g. `skills-sh`) and isn't directly installable — use `find.sh` to discover skills, then install them from their actual hubs. Exit code **127** means the driver CLI is missing (see above).

For the full table of exit codes per script, see [references/REFERENCE.md](references/REFERENCE.md#exit-codes).

## Discovery model (no scheduled scans)

Discovery happens **only as a side-effect** of workflows 1 and 2. There is no `discover.sh`, no cron, no auto-registration. The agent's job is to spot the `== NEW HUBS ==` block in `find.sh` output and the `[notice]` line in `install.sh` output, and ask the user in plain language.

## Layout

```
skill-issue/
├── SKILL.md
├── assets/
│   ├── registry.json          # curated hubs (ships with skill)
│   └── config.example.json    # copy to ~/.config/skill-issue/config.json
├── references/
│   ├── REFERENCE.md           # config schema, driver contract, troubleshooting
│   └── registry.schema.json
└── scripts/
    ├── _lib.sh
    ├── browse.sh
    ├── install.sh             # dispatcher → drivers/<installer>.sh
    ├── find.sh
    ├── register-hub.sh
    └── drivers/
        ├── npx-skills.sh
        ├── clawhub.sh
        └── git-symlink.sh
```

For driver contract, full config schema, troubleshooting, and how to add a new installer, see [references/REFERENCE.md](references/REFERENCE.md).
