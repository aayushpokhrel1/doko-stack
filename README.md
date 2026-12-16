# Doko

*A doko is the Nepali carrying basket. This one carries a stack of tools for Claude Code.*

[![CI](https://github.com/aayushpokhrel1/doko-stack/actions/workflows/ci.yml/badge.svg)](https://github.com/aayushpokhrel1/doko-stack/actions/workflows/ci.yml)
[![License: Apache 2.0](https://img.shields.io/badge/License-Apache_2.0-blue.svg)](LICENSE)

**Five tools that make Claude Code cheaper to run, better at remembering, reachable from a phone,
sharper at design, and honest about what is in progress. One command installs the core of all
five, and ends with a list of what each still needs from you.**

Each tool is its own public repo with its own tests and installer. This repo shows how they fit
together and installs the lot. It never copies a tool's code: it clones or pulls each tool and runs
that tool's own installer.

## The tools

| Tool | What it does |
| --- | --- |
| [delegation-pipeline](https://github.com/aayushpokhrel1/delegation-pipeline) | Hands file-edit work to cheap models (DeepSeek by default) with `delegate "<task>"`, including `--verify` and `--commit`, so Claude's tokens go to the thinking. Its `/orchestrate` skill routes each task of a plan to one of those workers or to a Claude subagent. `delegate advise` recommends the orchestrator's own model and effort for the project's phase and the task, with evidence from past sessions |
| [knowledge-pipeline](https://github.com/aayushpokhrel1/knowledge-pipeline) | One Obsidian vault for everything worth keeping, maintained by Claude through the claude-obsidian plugin, plus Graphify for code. Ships `vault-note.py` (appends a note by file path, never through a shell) the `project-scaffold` skill that sets up a project's standard docs, and `/update-docs`, the sweep that keeps them true |
| [continuation-pipeline](https://github.com/aayushpokhrel1/continuation-pipeline) | Drive the Claude Code session on your workstation from your phone, over a private Tailscale network with no open ports. SSH and tmux for full control, or a mobile app bridge |
| [Design-Pipeline](https://github.com/aayushpokhrel1/Design-Pipeline) | `/design-pipeline` critiques a frontend's look and feel, then fixes it by calling impeccable, Emil Kowalski's skills and ui-ux-pro-max. It can hand the edits to the delegation pipeline |
| [wipboard](https://github.com/aayushpokhrel1/wipboard) | A board of every repo's work in progress, read out of git instead of typed in, so it cannot go stale about activity. On [PyPI](https://pypi.org/project/wipboard/) |

## How they connect

```
  Design-Pipeline, other skills  --- hand edits to ---->  delegation-pipeline

  Design-Pipeline, any session   --- send lessons to -->  one vault (knowledge-pipeline)

  wipboard, continuation-pipeline --- read ------------->  your folder of repos

  project-scaffold, /update-docs --- write ## Phase ---->  each repo's CLAUDE.md
  delegate advise, wipboard       --- read ------------->  that ## Phase line
```

- **Edits flow to the delegation pipeline.** Design-Pipeline and other skills hand well-specified
  file edits to cheap workers rather than spending Claude tokens on them.
- **Lessons flow to one vault.** Knowledge-Pipeline's `vault-note.py` and Design-Pipeline both
  write what a session learned into the same Obsidian vault, so a lesson from one project is there
  for the next.
- **Two tools read your repos.** wipboard shows a row per repo, and Continuation lets you pick any
  of them from your phone. That is why the tools stay separate repos, side by side in one folder,
  not merged into one.
- **A project's phase is declared once.** A `## Phase` line in the project's `CLAUDE.md`
  (`building (since 2026-11-20): note`) is written by the scaffold and kept true by `/update-docs`.
  `delegate advise` turns it into advice on the orchestrator's model and effort, and wipboard shows
  it as the project's stage.

## Install

Needs git, Python 3.11+, and either [uv](https://docs.astral.sh/uv/) or pipx (pip works as a last
resort). [Claude Code](https://claude.com/claude-code) on PATH adds the plugin halves.

```bash
git clone https://github.com/aayushpokhrel1/doko-stack
cd doko-stack && ./install.sh          # Linux, macOS, Git Bash
```

```powershell
git clone https://github.com/aayushpokhrel1/doko-stack
cd doko-stack; ./install.ps1           # Windows PowerShell
```

The tools go into **`tools/` inside this repo** by default (gitignored), so one folder holds the
whole stack. Pass a folder to put them elsewhere: `./install.sh ~/code` or
`./install.ps1 -Dir C:\code`. A tool you already have there is found by its git remote, whatever its
folder is called, and pulled instead of cloned again. Re-run any time to update.

**Keep the checkouts where they are.** The installed skills and the `delegate` launcher point into
them, so moving or deleting that folder breaks them. If you move it, re-run the installer from the
new place.

### What it installs

The safe core of each tool: files under `~/.claude` and a user-level tool install. It never uses
sudo or an elevated shell, and never touches SSH, Tailscale or WSL.

| Tool | Installed by this repo |
| --- | --- |
| delegation-pipeline | `~/.claude/bin/delegate`, its config, and the `/delegate` and `/orchestrate` plugin |
| knowledge-pipeline | the `project-scaffold` skill and `~/.claude/bin/vault-note.py` |
| Design-Pipeline | the `design-pipeline` skill, linked so a `git pull` updates it |
| wipboard | the `wipboard` command and the `/wipboard` plugin |
| continuation-pipeline | cloned only (its setup changes system settings, see below) |

One tool failing does not stop the others; the summary marks it and the installer exits non-zero.

### Full setup, per tool

The installer ends by printing this list with your own paths filled in.

- **delegation-pipeline**: a DeepSeek API key for the default backend (`DEEPSEEK_API_KEY` or
  `~/.claude/delegate.config.json`). OmniRoute (`npx omniroute`) only if you opt into the
  `free` backend.
- **knowledge-pipeline**: its `setup.sh` (Linux, macOS, WSL) or `setup.ps1` (Windows) installs
  Graphify, clones claude-obsidian and builds the vault. On Windows the vault is written from WSL
  and needs POSIX metadata on the mount; its README walks through it. Then install
  [Obsidian](https://obsidian.md).
- **continuation-pipeline**: Tailscale on the workstation and on the phone, then its `setup.sh`
  (uses sudo) or `setup.ps1` from an elevated PowerShell, which install the SSH server and the `cc`
  helper. The mobile app bridge is optional.
- **Design-Pipeline**: the design skills it calls (impeccable, Emil Kowalski's skills,
  ui-ux-pro-max). Its dependency check, printed during the install, marks each missing one and
  names the repo to install it from.
- **wipboard**: `wipboard init <folder>` to register your folder of repos, plus the tools folder
  (`tools/` by default) to see the five tools as rows. The phone Worker is optional.

## Where your code goes

No tool here has a server, an account or telemetry. The one that sends your code anywhere is
delegation-pipeline: each delegated task sends the task text and the files the worker edits to the
model provider you configured, **DeepSeek by default**. Do not delegate in a repository you would
not send there. [SECURITY.md](https://github.com/aayushpokhrel1/.github/blob/main/SECURITY.md) has
the per-tool table and delegation-pipeline's
[PRIVACY.md](https://github.com/aayushpokhrel1/delegation-pipeline/blob/master/PRIVACY.md) the
detail.

## Contributing

Contributions need a one-time [CLA](https://github.com/aayushpokhrel1/.github/blob/main/CLA.md)
first; [CONTRIBUTING.md](https://github.com/aayushpokhrel1/.github/blob/main/CONTRIBUTING.md) says
why and how. Report security issues privately, as
[SECURITY.md](https://github.com/aayushpokhrel1/.github/blob/main/SECURITY.md) describes.

## License

Apache 2.0. Copyright © 2026 Enamel Vault LLC. Doko and the tool names are trademarks of Enamel
Vault LLC ([policy](https://github.com/aayushpokhrel1/.github/blob/main/TRADEMARKS.md)). Built for
Claude Code; not made or endorsed by Anthropic.
