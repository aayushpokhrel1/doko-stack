# Orchestrator effort advisor: design

Status: built and merged 2026-12-12 (delegation-pipeline #2, knowledge-pipeline #3, wipboard #1). Spans three tools (delegation-pipeline,
knowledge-pipeline, wipboard), which is why it lives in doko-stack.

## Intent and why

The delegation pipeline already cuts the Claude tokens spent on file edits, but the **orchestrator**
(the Claude session itself) runs at one fixed setting, usually Opus 5.5 at medium effort, whatever
the work is. Two problems follow:

1. The user still hits usage limits, even with orchestration.
2. Medium effort is more than some phases need (a docs sweep, running a plan whose tasks are all
   delegated) and the right amount for others (designing a schema boundary, debugging).

The advisor recommends an orchestrator setting (model plus effort) per project phase and per task,
backed by evidence from past sessions. It **advises only**. The user decides whether to switch.

The idea is model-agnostic: the user's own ladder is Opus-only (version and effort), but someone with
a bigger budget can put Fable on the ladder and use the same logic.

## Goals

- Lower Claude usage per finished task on phases that don't need medium effort.
- Advice that shows its evidence, so the user can check it.
- A report that shows whether following the advice caused rework, so the advice can be judged before
  anyone trusts it further.
- Works for any Doko user, not only this machine's setup.

## Non-goals

- **No automatic switching** in this version. Advise only. Auto-switching down may come later, and
  only once the report shows downgrades did not cause rework.
- No model call inside the advisor. It would spend usage to save usage, and its reasoning could not
  be checked against the log.
- Not choosing worker backends. `delegate` already does that.

## Anti-goals (a failure even if it technically works)

- Recommending lower effort for design, debugging or security work. Being underpowered there costs
  more than the tokens saved.
- Advice that saves tokens while rework rises, because the orchestrator's main job is reviewing
  worker diffs and a weaker review sends bugs downstream.
- Noise: advice on every prompt, or advice that repeats what the session is already running.

## Success, in a few weeks

Claude tokens per finished task go down on phases where advice was followed, and rework (below) does
not go up. `delegate advise --report` is what shows this.

## Constraints

- doko-stack rule: **never change a tool repo from here.** Each tool's piece lands in its own repo;
  doko-stack holds this spec and the "How they connect" update only.
- The advisor must be fast and offline: it runs inside a hook. No network, no model call.
- delegation-pipeline is stdlib-only Python 3.8+. The advisor follows that.
- Public repos: nothing personal (names, private project names) in shipped defaults or prompts.

## The model of a decision

Three levels, each with one job:

| Level | Set by | What it does |
| --- | --- | --- |
| **Project phase** | Declared by the user in the project's `CLAUDE.md` | Sets the default rung on the ladder |
| **Session task** | Inferred from the request (and, in `/orchestrate`, the plan's task types) | Moves the advice one rung up or down from the phase default |
| **History** | Session transcripts joined with `delegate-usage.jsonl` and git | Supplies the evidence line, and flags a phase that looks stale |

### The Phase line (format owned by delegation-pipeline)

In the project's `CLAUDE.md`:

```
## Phase
building (since 2026-11-20): kitchen sign-off flow
```

- Vocabulary is wipboard's: `idea spec building testing shipped parked`.
- One line under the heading: phase word, `(since YYYY-MM-DD)`, optional `: note`.
- **Missing or unparseable line:** the advisor still runs on task and history alone and says
  "no phase declared". It never fails because of it. Other Doko users will not have the scaffold.
- **Stale:** the same idea as wipboard's `!` and `stuck` flags. If the history disagrees with the
  declared phase (for example many commits since a `shipped` date, or a `spec` phase with weeks of
  code commits), the advice says so in one clause.

### The ladder (in `delegate.config.json`)

An ordered list of orchestrator settings, cheapest first, configured per user. Shipped default is a
generic effort-only ladder on the current Opus. Shape left to the builder; it must express
model id plus effort per rung. Phase to default-rung mapping is configurable with a shipped default.

**Open research item, not a guess:** whether an older Opus (5.0) uses less of a subscription's limit
than 5.5. If it does not, there is no reason to put it on a usage-saving ladder and the ladder is
effort only. Check before adding a version rung.

### Rework (the safety signal)

Counted per session or per repo window:

- `verify: failed` entries in `delegate-usage.jsonl`
- a re-delegation of the same repo shortly after a failure
- `Revert` commits in git

User corrections inside a session are a real signal but hard to detect reliably; left out of v1.

## Where the data comes from (recon done 2026-12-04)

- **Orchestrator side already exists.** Claude Code transcripts under
  `~/.claude/projects/<encoded-cwd>/<session>.jsonl` record `model`, `effort` and `usage` on each
  assistant message. Nothing new needs logging.
- **Worker side already exists.** `~/.claude/delegate-usage.jsonl` has one line per delegate run with
  `repo`, backend, tokens, `escalated_from` and `verify`.
- **Gotcha:** the delegate log's `repo` is a folder basename, and worktrees show up under their own
  names (for example a `<repo>-<worktree>` basename). The join from transcript (encoded full cwd) to
  delegate log (basename) has to handle that.

## Approaches considered

- **A. Session-start hook only.** Cheap and automatic, but judges before it knows the task.
- **B. Inside `/orchestrate` only.** Sees task types, but only covers orchestrated sessions, which
  are already the cheapest.
- **C. One engine, two callers.** Chosen by the user. A `delegate advise` command holds all the
  logic; a hook calls it with what it knows, and `/orchestrate` calls it again with the plan's task
  types. `delegate advise --report` shows the evidence.
- Dropped: a model-call judge (see non-goals).

## The pieces, in build order

1. **Engine and report** (delegation-pipeline). `delegate advise` reads the Phase line, the ladder
   and history, and prints one line of advice with its evidence. `delegate advise --report` prints,
   per project and phase: sessions, model and effort used, median Claude tokens per session, rework
   rate. Data before advice: the report is useful on day one even with nothing else built.
2. **The hook** (delegation-pipeline, shipped with its plugin). Calls the engine and puts the line
   into the session's context. Prints nothing when the advice matches what the session runs.
3. **`/orchestrate` call** (delegation-pipeline). When a plan is run, call the engine with the plan's
   task types and show the advice once, before the first task.
4. **Scaffold writes the Phase line** (knowledge-pipeline, `skills/project-scaffold`). Ask for the
   phase in the Step 2 interview; write `## Phase` into the generated `CLAUDE.md`; add one line to
   the generated "update" section: check the Phase line is still true. Gap-filling already works on
   existing repos, so re-running the scaffold adds the section where it is missing.
5. **wipboard reads the Phase line** (wipboard), as its stage source when present, so there is one
   place to declare a phase.
6. **doko-stack**: add the arrow to README "How they connect" (*project-scaffold writes Phase,
   delegate advise and wipboard read it*).

## Decided by the user

- Orchestrator stays Opus for this user; the choice is version and effort. Ladder is configurable so
  others can use Fable.
- Phases are declared, in a `## Phase` field in the project's `CLAUDE.md`, not in wipboard's store.
- Advise only for now.
- Approach C, built in the order above.
- The scaffold change is part of this work.

## Proposed by Claude (correctable)

- wipboard's stage vocabulary for phases.
- Delegation-pipeline owns the Phase format; the scaffold only writes it.
- Task adjusts the phase default by at most one rung, and never down for design, debug or security.
- Rework signals as listed; in-session corrections deferred.

## Settled after the builder check (Claude's calls, correctable)

- **What the session is running now.** The builder checks whether the hook payload carries model and
  effort. If it does not, fall back to the user's effort setting plus the most recent transcript in
  the same project folder. If neither is known, print the advice anyway (accept some noise rather
  than stay silent wrongly).
- **The token metric.** Report input, output, cache-write and cache-read tokens as separate columns,
  plus one weighted estimate using the API price ratios as a proxy for limit usage. Never a raw sum:
  cache reads dominate it and would make every comparison meaningless. The Opus 5.0 research item
  uses the same columns.
- **Which phase a past session belongs to.** The git history of `CLAUDE.md` holds every past Phase
  line with its date, so phase history is read from `git log -p CLAUDE.md`. Sessions before the first
  Phase line count as "no phase".
- **Rework attribution.** By repo and time: a delegate run or revert counts against the session whose
  start-to-end window contains it, in the same repo. `delegate` starts logging the full repo path
  alongside the basename from now on; older rows match on basename, plus a `<repo>-` prefix for
  worktrees, accepting the rare false merge on old data.
- **Task types.** A small fixed set the builder defines (at least design, debug, security, build,
  test, docs, chore). `/orchestrate` plans carry no types today, so the engine classifies each plan
  task's text with the same keyword classifier. No plan-format change.
- **Hook install.** The hook ships with the delegation-pipeline plugin only, which doko-stack already
  installs. A CLI-only user runs `delegate advise` by hand.
- **The Phase contract across repos.** This grammar is the contract, and each repo tests its own
  parser against these lines (no shared code, per the never-copy rule):
  `building (since 2026-11-20): kitchen sign-off flow` (valid, with note),
  `shipped (since 2026-10-01)` (valid, no note),
  `Building (since 2026-11-20)` (valid, case-insensitive),
  `deploying (since 2026-11-20)` (invalid word, treated as no phase),
  `building` (invalid, no date, treated as no phase).
  The scaffold offers only the six words in its interview, so it cannot write an invalid one.

## Left to the builder

- The ladder's config shape and the shipped phase-to-rung defaults.
- Which hook event (`SessionStart`, or the first `UserPromptSubmit` so the request is visible) and how
  to keep it to one line per session.
- The task classifier for a free-text request (keyword rules are fine; no model call).
- Window sizes for history and rework.
- Report formatting.
