---
name: prd-task-runner
description: Implement one task from a local PRD or backlog (prd.json by default). Picks the requested task-id or the next task that is not done, works on a local feature or PR-track branch strictly per the task's acceptance criteria, verifies with project checks, commits locally, and updates the local PRD file. Use whenever the user mentions prd.json, "continue the PRD", "take the next story", "run task <id>", or asks to work through a PRD or backlog step by step, even if no file is named.
---

# PRD Task Runner

Execute one task from the PRD file per invocation: preflight, select, understand (and confirm plan if non-trivial), branch, implement, verify, self-review, commit, update PRD, report. Then stop.

## Scope and local PRD

- **Solo development only.** This skill is strictly for solo work with a local PRD file. It does not support collaborative development on a shared PRD. All git operations are local: never check remote branches and never push unless the user explicitly asks.
- **Local PRD file.** The PRD file is a local working file excluded via `.gitignore` or `.git/info/exclude`, so it stays unchanged across branch switches. Never stage or commit it. If `git check-ignore -q <prd-file>` fails (tracked or not ignored), stop and ask before continuing.

## Inputs

- Optional `path`: path to the PRD file relative to the repo root. Default: `prd.json` in the repo root.
  - If `path` is given and missing, stop and tell the user. Do not search elsewhere.
  - If `path` is omitted and root `prd.json` is missing, search the repo (`find . -iname prd.json -not -path './.git/*' -not -path '*/node_modules/*' -not -path '*/.venv/*' -not -path '*/dist/*' -not -path '*/build/*' -not -path '*/target/*'`). One match: use it and inform the user. None or multiple: ask; do not guess.
- Optional `task-id`: exact id of the task to run. Without it, select as described in step 2.

Below, **the PRD file** refers to the resolved file.

## Conventions

### Task status and PR tracks

- A task is **done** when its status marker says so, following the file's convention (e.g., `"status": "done"` or `"passes": true`). Any other state (todo, in progress, blocked, missing) is **not done**. If the convention is unclear, ask.
- Tasks may specify a pre-assigned `"branch"` field. Multiple tasks sharing the same `"branch"` form a single **PR track** and are committed sequentially in that branch. Tasks without `"branch"` get their own feature branch.
- Each done task records its `"branch"` and `"commit"` (short SHA), reusing the file's existing field names if present.

### Memory across runs

Maintain two distinct memory tiers without creating extra files:

1. **PRD memory (`"memory"` root object in the PRD file)** — tactical, lives only for this PRD. Read in Preflight; updated in step 8. Suggested structure (extra keys allowed when needed):
   - `commands`: exact check/test/lint/build commands discovered for this repo.
   - `decisions`: PRD-specific design choices that later tasks must stay consistent with.
   - `gotchas`: non-obvious env vars, test fixtures, or quirks affecting this PRD.
   - `knownFailures`: pre-existing test/lint failures confirmed on the base branch.
2. **Repository memory (`AGENTS.md`)** — long-lived, repo-wide truths that stay valid after the PRD is gone (undocumented build/test commands, architecture invariants, repo-wide rules). Because `AGENTS.md` is tracked in git, **never edit it silently inside a task branch**; propose 1–2 candidate lines in the final report and edit only if the user confirms.

**Memory filter:** Record only facts that save future runs time, tokens, or mistakes. Never record task summaries (use `git log` / task `notes`), obvious code facts, or debugging dead-ends. Keep entries to one concise line, deduplicate before adding, and prune stale entries (e.g., a `knownFailure` that now passes).

## Workflow

Follow the steps in order. Do not skip verification, self-review, or git steps.

### 1. Preflight

1. Verify this is a git repository (`git rev-parse --is-inside-work-tree`). If not, stop and tell the user.
2. Read the PRD file (including its `memory` object, if present) and confirm it is git-ignored.
3. Read project docs (`AGENTS.md`, `README.md`, `CONTRIBUTING.md`) for an integration branch, branch/commit conventions, and verification commands. Follow them.
4. Run `git status --short` and `git branch --show-current`.
   - Uncommitted changes: stop and ask how to proceed (stash, commit separately, or continue — note that continuing is only safe if the task does not touch those same files; leave them unstaged and out of all task commits).
   - Detached HEAD: stop and ask.
5. Identify the **default branch**:
   - integration branch named in the PRD or project docs;
   - else `git symbolic-ref --short refs/remotes/origin/HEAD` without `origin/`;
   - else `main` or `master` if exactly one exists locally (`git rev-parse --verify --quiet <name>`);
   - else ask the user.

### 2. Select the task

1. If `task-id` is given, match `id` as an exact trimmed string (`3` matches `"3"`; no fuzzy matching). Ordering does not apply and no other task is touched.
   - No match or multiple matches: stop, list the ids of tasks that are not done, and ask.
   - Already done: stop and report (including recorded branch/commit). Re-run only if the user explicitly confirms.
2. If `task-id` is omitted, pick the **next task that is not done**:
   - If tasks have an explicit `order` or `priority` field, follow it (lowest `order` first; `"high"` before `"low"`; if numeric `priority` direction is unclear, check PRD docs or ask once; break ties by file order).
   - Otherwise, take the first task that is not done in file order. Do not reorder by what looks easiest.
3. Check dependencies (`dependsOn`, `blockedBy`, or similar) in both cases:
   - Dependency that is not done: stop, name it, and ask whether to work on it first.
   - Done dependency with a **different** recorded branch that still exists locally and is listed by `git branch --no-merged <default-branch>`: stop and ask whether it was already squash/rebase-merged, whether to branch from it, or whether to wait for merge. (Dependencies sharing the same branch are already present in that branch.)
4. If `task-id` is omitted and every task is done, report that the PRD is complete and stop without modifying files or branches.

### 3. Understand and plan

Read the selected task and any top-level PRD constraints in full: goal, acceptance criteria (these define "done"), constraints/non-goals, previous `notes`, and task-specific check commands. Then inspect only the relevant parts of the codebase.

- **Ambiguities:** If an acceptance criterion is ambiguous or contradicts the code in a way that affects the outcome, ask one focused question before coding. For minor ambiguities, make a reasonable assumption and list it in the report.
- **Plan gate:** For small, straightforward tasks, proceed directly. For non-trivial tasks (architectural choices, schema or public API changes, new dependencies, >~5 files, or an estimated large diff >~500 lines of hand-written code), present a brief 3–5 bullet plan (approach, files to touch, risks/assumptions, and whether to split into sub-tasks or incremental commits) and wait for confirmation before writing code.

### 4. Prepare the branch

Never commit task changes to the default branch.

1. **If the task has a pre-assigned `branch` and it already exists locally:**
   - Already on it: stay on it.
   - Exists locally and belongs to this PRD's track (other tasks share it or reference it): switch to it (`git switch <branch-name>`). If an unrelated branch with that name already exists, stop and ask.
   - Record the default branch as the **base branch**.
2. **Otherwise (creating a new branch):**
   - If the current branch is not the default branch, stop and ask whether to branch from it anyway or switch to the default branch first. Record the chosen branch as the **base branch**.
   - Use the task's pre-assigned `branch` if given. Otherwise pick the main change type (`feat`, `fix`, `refactor`, `perf`, `test`, `docs`, `build`, `ci`, `chore`), name it `<type>/<short-summary>` (2–5 lowercase ASCII words separated by hyphens, e.g. `feat/add-rate-limiter`, unless project docs define another convention), and confirm `git branch --list <branch-name>` is empty (if it exists, stop and ask).
   - Create and switch to it: `git switch -c <branch-name>`.
3. Tell the user in 1–2 lines which task was selected (id, title, selection reason) and the branch name, then proceed.

### 5. Implement

- Make the smallest clean change that satisfies all acceptance criteria and constraints.
- Match existing code style, patterns, and helpers.
- Add or update tests covering the acceptance criteria when the project has a test suite.
- Do not refactor unrelated code, upgrade dependencies, or start the next task. Note unrelated issues in the report instead.
- If a large task was approved for incremental commits in step 3, run checks and commit each verified milestone as you go rather than slicing retroactively at the end.

### 6. Verify

Verification is mandatory; no task is done without concrete evidence.

1. Run all applicable project checks. Command priority: task-defined → `memory.commands` → Preflight docs → project manifests (`package.json`, `Makefile`, `justfile`, `pyproject.toml`, etc.) → language defaults:
   - formatter and linter
   - type checker
   - unit and integration tests (full suite, or all affected packages)
   - build
2. Verify every acceptance criterion one by one with concrete evidence (passing test, command output, or observed runtime behavior — run the code when possible).
3. Fix failures at their root cause and re-run. Never weaken/skip/delete tests or disable linters.
4. **Pre-existing failures:** Ignore failures in untouched code that also fail on the base branch (or on the current branch before your changes); do not fix them and do not treat them as blockers:
   - If already listed in `memory.knownFailures`, ignore and mention in the report.
   - Otherwise confirm on the base branch (e.g. via a temporary `git worktree` — **always remove it afterwards with `git worktree remove`**; if missing untracked dependencies like `node_modules`/`.venv` block running checks in a clean worktree, tell the user and ask). Record confirmed failures in `memory.knownFailures`.
5. If the same failure persists after 3 fix attempts, or a criterion cannot be verified in this environment, go to **Blocked tasks**.

### 7. Self-review and commit

All commits happen in the task's branch from step 4.

1. **Self-review diff:** Run `git status` and review the full `git diff` to verify:
   - Every acceptance criterion is fully implemented (nothing half-wired).
   - No debug leftovers (`console.log`, `print`, `dbg!`, commented-out code, stray `TODO`s).
   - No unintended out-of-scope edits or formatting churn.
   - No secrets, `.env`, stray artifacts, or the PRD file.
2. **Commit granularity:** Default to **one atomic commit per task**. Split into multiple commits only when separating distinct noise (e.g., generated code, lockfile, schema migration, mechanical refactor) from core logic, or when hand-written changes exceed ~500 lines and form clear independent units. Keep tests with the code they cover; no "fix typo" or cleanup commits.
3. **Stage and commit:** Stage files explicitly by path (never `git add -A` or `git add .`). Follow the repository's commit convention (`git log --oneline -10`), else Conventional Commits:
   - **Title:** max **72 characters** (up to **80 characters** only in extreme cases).
   - **Body (optional, when context/why helps):** 1–2 short paragraphs, wrapped at **72 characters per line**.
4. **Hooks and safety:** Let pre-commit hooks run. If a formatter hook modifies files, re-stage them by path and commit again. If a hook errors, fix the cause and retry. Never use `--no-verify`, `--force`, `git reset --hard`, or `git branch -D`.
5. Confirm with `git status` (clean tree, aside from pre-existing dirty files kept in Preflight) and `git log --oneline <base-branch>..HEAD`.
6. Stay on the branch. Do not push or switch branches unless asked.

### 8. Update the PRD file

Only after verification passed and commits are created:

1. Mark the task as **done** using the file's status convention.
2. Record `"branch"` and `"commit"` (short SHA of the latest task commit) on the task, using existing field names if present.
3. Optionally append a short factual line to the task's `notes` field if it already exists. Do not add other unexpected task fields.
4. Update root `"memory"` (`commands`, `decisions`, `gotchas`, `knownFailures`) only when genuinely useful per the **Memory filter** above; keep entries concise and deduplicated.
5. Make a minimal, precise text edit preserving key order, indentation, and trailing newline. Never rewrite the file with `jq` or any reformatting tool.
6. Validate JSON with `jq empty <prd-file>` (or `python3 -m json.tool <prd-file>`) and re-read the edited sections. Do not commit the PRD file.

### 9. Report and stop

Reply briefly with:

- Task id and title.
- Branch name and base branch (plus whether all tasks sharing this branch are now done and ready for PR/review).
- What changed (files and behavior, a few lines) and any assumptions from step 3.
- Verification results: commands run, status of each acceptance criterion, and any ignored pre-existing failures.
- Commits created (short hash and title).
- Confirmation that the PRD file was updated (status, branch, commit, and any `memory` updates).
- Candidate lines for `AGENTS.md`, if any repo-wide long-lived rule was discovered (do not edit `AGENTS.md` without confirmation).
- The next task that is not done (id, title, and branch if assigned).

Do not start the next task automatically. Loop through multiple tasks only if explicitly asked: stay on the current branch when the next task shares it, or switch back to the default branch before starting a different branch, repeating steps 1–9 for each task.

## Blocked tasks

If the task cannot be completed (3 failed fix attempts on the same error, missing credentials/services, unclear requirements, unmet dependency):

1. Do not mark the task as done.
2. Do not commit half-working code as finished, and do not discard work or delete the branch without confirmation:
   - **No commits for this task yet:** leave changes on the branch and ask whether to commit as WIP, continue after unblocking, or discard (restore modified files with `git restore <files>`, delete only new files you created; if the branch has no commits at all, switch to the base branch and run `git branch -d <branch-name>`).
   - **Commits already exist on the branch:** leave it intact and ask whether to keep or roll back/delete.
3. If the task has a `notes` field, you may add one short line explaining the blocker (do not change status).
4. Report what is blocking, what you tried, and what you need from the user.

## Rules summary

- Solo development, strictly local git, local git-ignored PRD file (never committed).
- One task per run, in its PR-track branch or dedicated feature branch; never commit to the default branch.
- Follow task conditions strictly; pause with a short plan on non-trivial tasks.
- No "done" without verification, evidence for every acceptance criterion, and a diff self-review.
- Default 1 atomic commit per task; explicit staging; title ≤72 chars (80 max), optional 1–2 paragraph body wrapped at 72 chars; no `--no-verify` or push unless asked.
- Update the PRD file minimally (`status`, `branch`, `commit`, and concise `memory` when warranted); propose `AGENTS.md` updates instead of editing silently.
- When blocked or unsure, stop and ask — never discard work silently.
