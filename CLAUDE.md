# Working in this repo

**Doko** (repo `doko-stack`, formerly claude-code-stack) is the public parent repo for Aayush's
Claude Code tools. It explains what the
five tools are and how they connect, and it installs all of them with one command by cloning or
pulling each tool's own repo and calling that tool's own installer. The design is in
`docs/superpowers/specs/2026-11-30-doko-stack-design.md`.

## Where things are written down

| File | What it holds |
| --- | --- |
| `README.md` | What the stack is, what each tool does, how they connect, how to install. The repo is public, so this is the product |
| `PRODUCT.md` | **Gitignored** (public repo). Who it is for, decisions, what is deferred and why. The canonical copy is in the vault at `Projects/doko-stack/PRODUCT.md` |
| `CLAUDE.md` | This file. Auto-loaded every session |
| `HANDOVER.md` | **Gitignored.** Current state only |
| `docs/OPERATIONS.md` | Run, verify, CI, environment traps |
| `docs/superpowers/specs/` | The design of one feature, written before building it. `YYYY-MM-DD-<feature>.md`. Tracked |
| `docs/superpowers/plans/` | **Gitignored** (public repo). Task breakdowns. Canonical copies go in the vault |
| a **code comment at the site** | A rule about specific code |
| the **Obsidian vault** | A lesson that would change how I work on a *different* project |
| nowhere | A dated narrative of what you did today. `git log` already holds it, in more detail |

There is deliberately **no `DESIGN.md`**: there is no UI.

## The handover

`HANDOVER.md` is gitignored and lives on this machine only, so nothing durable may go in it. Before
adding a line, ask whether it will still be true in a month. If yes, it belongs in a permanent doc
or the vault. On FamilyRecipes the handover reached 1,365 lines, contradicted itself, and caused
real wrong work.

## Where knowledge goes

A lesson has exactly one home, chosen by how far it reaches:

- **A rule about specific code goes in a comment AT that code.** The most reliable form by a
  distance: you cannot edit the function without reading the warning above it.
- **A lesson that generalises goes in the vault**, phrased so it is useful on another project, with
  this one as the example.
- **Neither means it was not a lesson.**

**Do not create a `LESSONS.md`.** It was tried on FamilyRecipes on 2026-09-27 and deleted the same
day: every entry was already a third copy. Prefer a mechanical defence (a failing test, a CI job, a
grep, an unavoidable comment) over a written one. The failure mode is not ignorance, it is not
re-reading.

## When Aayush says "update"

"Update the docs", "update everything" or just "update" means **all of it, in this turn**:

1. **The vault**, `C:\Users\aayus\Documents\Knowledge-Vault\Projects\doko-stack\`. Add what
   this session learned that is worth keeping. Write the note to a file, then append it with:

   ```bash
   python ~/.claude/bin/vault-note.py doko-stack <scratchpad>/note.md
   ```

   Note content must never reach a command line, because a shell executes the backticks in it.
   Keep the vault's `PRODUCT.md` in step with the local one.
2. **Every doc in this repo**, not only the one already open.
3. **The handover**, current-state numbers only.

**Updating docs means making them TRUE, not just appending what shipped.** Correct or strike a stale
claim where it sits, and cross-check every number against reality rather than trusting the file.

## Project rules

- **The name is "Doko" to read and `doko-stack` in anything technical.** Never ship a package,
  command or env var named plain `doko`: it is taken on PyPI and npm and by an existing CLI. Keep
  "Claude" out of names (Anthropic's trademark); "for Claude Code" in a description is fine.
  Enamel Vault LLC owns all six repos (IP assignment signed 2026-11-30), and every LICENSE says
  "Copyright (c) 2026 Enamel Vault LLC" under Apache 2.0. Doko is a product name of Enamel Vault LLC,
  never the business itself: copyright, README footers and any seller name say "Enamel Vault
  LLC", or Doko would need an Ohio trade name filing. PRODUCT.md has the why.

- **Verify:** `python -m unittest discover -s tests -v`, then `bash tests/test-install.sh` and
  `./tests/test-install.ps1` (each runs the real installer against a temp HOME and asserts what
  landed). CI runs them on Linux and Windows.
- **Never copy a tool's code or install logic into this repo.** Clone or pull the tool and call its
  own installer. A copy goes stale and competes with the original.
- **`tools.txt` is the only list of tools.** Both installers read it; never add a second list.
- **Never change a tool repo from here.** If a tool's installer needs a change, make it in that
  repo.
- **The installer never makes system changes** (sshd, Tailscale, WSL, sudo, elevation). Those stay
  in each tool's own full setup, which the installer only names.
- On Windows call `python`, not `python3`.

## Ops briefs

Implementation work can arrive as a numbered brief (`<id>-<slug>.md`) from the ops pack, which
lives outside this repo. Aayush approves anything public or financial.

1. Read the whole brief, including "Do not claim / do not build".
2. Check the ops pack's `approved-claims.md` before writing any user-facing copy. If a claim is not
   listed as approved, do not make it.
3. Work on a branch named `ops/<brief-id>-<slug>`. One brief, one branch, one PR where possible.
4. Meet every acceptance criterion, or report exactly which you could not and why.
5. Run the verify commands above. Do not claim success without evidence.
6. Put the brief ID in the commit message. Report back: status, commit/PR, deviations, follow-ups.
7. Anything that changes public claims, pricing, privacy or data handling: stop and ask Aayush.

Standing rules for Doko copy and code:

- No invented metrics, users, testimonials, revenue or features. No secrets, EIN, bank or personal
  data in code, briefs or commits.
- Apache-2.0 everywhere. A CLA and trademark policy must land before any external contribution is
  accepted.
- Say plainly that delegated work sends task text and file contents to the worker's provider
  (DeepSeek by default). Never hide or soften that data flow.
- Never claim "one command installs everything" (it installs the safe core only), and never imply
  Anthropic endorsement.

## graphify

This repo has a knowledge graph in `graphify-out/` (gitignored, kept fresh by the global post-commit
hook). For codebase questions run `graphify query "<question>"`, `graphify path "A" "B"` or
`graphify explain "X"` before grep. There is no `GRAPH_REPORT.md` (it needs a separate
`graphify cluster-only .`); the graph alone is enough for query, path and explain.
