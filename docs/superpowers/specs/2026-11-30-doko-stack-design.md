# doko-stack: design

Approved by Aayush on 2026-11-30.

## Intent

Five Claude Code tools live in five public repos, each with its own README and installer. Someone
who finds one has no way to see the rest or how they fit, and setting up a new machine means
reading five READMEs. This repo is the showcase and the one command: a README that explains the
stack, and an installer that puts the safe core of every tool in place, then says plainly what each
one still needs for its full setup.

## Goals

- `./install.sh` (Linux, macOS, Git Bash) or `./install.ps1` (Windows PowerShell) installs the safe
  core of all five tools.
- The README says what the stack is, what each tool does, how they connect, and how to install.
- CI proves the installer works on Linux and Windows against a throwaway HOME.

## Non-goals

- Copying any tool's code or install logic. The installer clones or pulls each tool and calls its own
  installer; a copy would go stale and compete with the original.
- Submodules or a monorepo. The tools stay separate repos; they just live in one folder.
- A `curl | bash` bootstrap. Clone-then-run is one line.

## Anti-goals

- **The installer makes a system change.** No sshd, Tailscale, WSL, sudo or elevated shell. If it
  works but touches any of those, it has failed.
- **It duplicates a checkout that already exists** under a different folder name.
- **It hides a failure.** One tool failing must not stop the others, and must not exit 0.

## Approaches

1. **Two thin shell scripts plus a shared tool list (picked).** `install.sh` and `install.ps1`, one
   function per tool, each calling that tool's own installer for the matching shell. The tools'
   installers are already split by shell, so the parent follows the same split.
2. **One Python installer.** Saves keeping two scripts in step, but it would still shell out to each
   tool's bash or PowerShell installer, so it adds a layer without removing one.
3. **Install everything, with the system-changing parts behind flags.** Declined: CI cannot cover
   them, and they change SSH, networking and WSL, which a one-shot installer should not do.

## Design

### Usage

```
./install.sh [DIR]
./install.ps1 [-Dir DIR]
```

`DIR` is where the tools live. It defaults to `tools/` inside this repo (gitignored), so one folder
holds the whole stack and a new user's tools never spill into whatever folder they cloned into.
(Changed on 2026-11-30 from "the folder that holds this repo".)

### The tool list

`tools.txt`, one tool per line: `<name> <git url>`. Both installers read it. The name picks the
install function. A name without a function is an error, which keeps the list and the scripts in
step.

### Find or clone

For each tool:

1. Look in DIR's immediate subfolders for a git checkout whose `origin` URL matches the tool's,
   both reduced to lowercase `owner/repo` so the https and SSH (`git@github.com:owner/repo`) forms,
   any case, with or without `.git` or a trailing `/`, all match. Local folder names differ from
   repo names ("Delegation Pipeline"), so matching on the name would clone a duplicate.
2. Found: `git pull --ff-only`. A pull that fails (local changes, diverged) is a warning, and the
   install runs on the checkout as it is.
3. Not found: `git clone` into `DIR/<name>`.

### Install, per tool (the safe core)

| Tool | What the installer runs | What lands |
| --- | --- | --- |
| delegation-pipeline | its `install.sh` / `install.ps1`; then, if `claude` is on PATH, `claude plugin marketplace add aayushpokhrel1/delegation-pipeline` (skipped when `claude plugin marketplace list` already has it) and `claude plugin install delegation-pipeline` | `~/.claude/bin/delegate`, `~/.claude/delegate.config.json`, and the `/delegate` and `/orchestrate` plugin |
| knowledge-pipeline | sources `scripts/install-scaffold.sh` and calls `install_project_scaffold` (PowerShell: dot-sources `scripts/install-scaffold.ps1` and calls `Install-ProjectScaffold`) | the `project-scaffold` skill and command, `~/.claude/bin/vault-note.py`, `~/.claude/project-scaffold.config.json` |
| design-pipeline | its `scripts/install.sh` / `scripts/install.ps1` | the `design-pipeline` skill linked into `~/.claude/skills/`, plus its dependency report |
| wipboard | `uv tool install wipboard`, else `pipx install wipboard`, else `python -m pip install --user wipboard`; then, if `claude` is on PATH, `claude plugin marketplace add aayushpokhrel1/wipboard` (skipped when already registered) and `claude plugin install wipboard@wipboard` | the `wipboard` command and the `/wipboard` plugin |
| continuation-pipeline | clone or pull only | the checkout; its setup is named in the summary, not run |

Both installers set `DOKO_STACK=1` for the run. delegation-pipeline's own installer reads it and
skips its "now install the plugin yourself" lines, since the step above does exactly that.

### Failures

Each tool runs on its own; a failure is recorded and the next tool runs. The installer exits non-zero
if any tool failed, and the summary marks which.

### Closing summary

One block per tool: installed or failed, then what its full setup still needs.

- **delegation-pipeline**: a DeepSeek key for the default backend (`DEEPSEEK_API_KEY` or
  `~/.claude/delegate.config.json`), and OmniRoute (`npx omniroute`) only if you opt into the free
  backend.
- **knowledge-pipeline**: its `setup.sh` / `setup.ps1` for Graphify, the claude-obsidian checkout and
  the vault (on Windows, WSL with POSIX metadata on the mount), plus Obsidian itself.
- **continuation-pipeline**: Tailscale on the workstation and the phone, then its `setup.sh` (sudo)
  or `setup.ps1` (elevated). The app-path bridge is optional.
- **design-pipeline**: nothing if its dependency check said ok on every line; each `MISSING`
  line names the upstream repo to install that skill from.
- **wipboard**: `wipboard init <DIR>` to register the folder of repos. The phone Worker is optional.

### README

What the stack is; a table of the five tools (what each does, link); how they connect; the install
command; the same "full setup" list as the summary.

### CI

GitHub Actions, `ubuntu-latest` and `windows-latest`. Each job points HOME (and USERPROFILE on
Windows) at a temp folder, runs the installer into a temp DIR, then asserts:
`~/.claude/bin/delegate`, `~/.claude/skills/project-scaffold`, `~/.claude/bin/vault-note.py`,
`~/.claude/skills/design-pipeline`, and a runnable `wipboard`. A fake `claude` on PATH records the
plugin commands, so the plugin step runs and the test asserts both `plugin install` calls, and that
delegation-pipeline's plugin hint is not printed twice. The handover budget test runs too.

## Left to the builder

- How the PowerShell installer makes `$HOME`-based tool installers see the temp HOME in CI.
- Exact wording of the summary and README.
