---
name: prd-task-runner
description: Work through a prd.json file one task at a time. Picks the task given by the optional task-id argument (or, if no task-id is given, the first unfinished task), implements it strictly according to that task's own conditions (acceptance criteria, constraints, notes) in a dedicated feature branch, verifies the result with the project's checks, commits to git as one or several logically grouped commits, and marks the task as done in prd.json. Use this skill whenever the user mentions prd.json, "next task from the PRD", "take the next story", "continue the PRD", "run task <id> from the PRD", or asks to execute a PRD/backlog step by step, even if they do not name the file explicitly.
---

# PRD Task Runner

Execute exactly ONE task from `prd.json` per invocation: select it, create a feature branch for it, implement it, verify it, commit it, mark it done, report. Then stop.

## Inputs

- Optional argument `path`: path to the PRD file. Default: `prd.json` in the repository root.
- Optional argument `task-id`: the id of the task to execute. If it is given, execute exactly that task. If it is not given, execute the first unfinished task in file order (see step 2).
- Read additional file `prd_guide.md` if exists in the repository root.
- If the file is not found at the given or default path, search the repo (`git ls-files | grep -i prd.json`). If there is still no match or there are several candidates, ask the user which one to use. Do not guess.

## Workflow

Follow the steps in order. Do not skip verification or the git steps.

### 1. Preflight

1. Read the whole PRD file.
2. Run `git status --short` and `git branch --show-current`.
   - If the working tree has uncommitted changes unrelated to this task, stop and ask the user how to proceed (stash, commit separately, or continue). Never mix unrelated changes into the task commits.
   - If on a detached HEAD, stop and ask.
3. Record the current branch as the **parent branch**: the feature branch for this task will be created from it. If the parent branch is not the repository's default branch (or the integration branch named in the project docs), stop and ask the user whether to branch from it anyway (for example, because the task depends on work that is not merged yet) or to switch to the default branch first.
4. Check whether the PRD or project docs (`AGENTS.md`, `README.md`, `CONTRIBUTING.md`, `Makefile`, CI config) define a branch convention, commit convention, or the exact verification commands. Follow them.

### 2. Select the task

1. If the `task-id` argument is given, take exactly the task whose `id` equals it. Compare ids as exact strings, ignoring surrounding whitespace; a numeric id is compared by its text (`3` matches `"3"`). Do not use fuzzy or partial matching, and do not pick a different task instead.
   - If no task has this id, or several tasks have it, stop and tell the user. In the first case, list the ids of the unfinished tasks. Ask which task to run.
   - If the task is already marked as finished, stop and tell the user. Do not execute it again and do not change any files, unless the user explicitly confirms a re-run.
   - The file order and the "first unfinished task" rule do not apply when `task-id` is given. Do not touch any other task.
2. If the `task-id` argument is not given, take the **first unfinished task in file order**. Do not reorder by priority or by what looks easiest, unless the file itself declares an explicit ordering field and the user confirms it.
3. If the selected task has dependencies (`dependsOn`, `blockedBy`, or similar) that are not finished, stop. Report which dependency is unfinished and ask the user whether to work on the dependency first. This applies in both cases, with or without `task-id`.
4. If `task-id` is not given and every task is finished, report that the PRD is complete and stop. Do not change any files and do not create a branch.
5. Tell the user which task you picked (id and title) in one or two lines and whether it was selected by `task-id` or as the first unfinished one, then continue without waiting for confirmation.

### 3. Understand the task conditions

Read the selected task in full and extract every condition that applies to it:

- Description and goal.
- Acceptance criteria. These define "done".
- Constraints and non-goals (libraries to use or avoid, files not to touch, performance or compatibility requirements).
- Notes left by previous runs (a non-empty `notes` field may explain an earlier failed attempt).
- Any task-specific verification commands.
- Top-level PRD sections that apply globally (tech stack, conventions, definition of done).

Then explore only the relevant parts of the codebase. If an acceptance criterion is ambiguous or contradicts the code, ask the user one focused question before writing code. Otherwise state your assumption and proceed.

### 4. Create the feature branch

Every task is implemented in its own feature branch. Never commit task changes to the parent branch.

1. Choose the type of the change: `feat` (new behavior), `fix` (bug fix), `refactor`, `perf`, `test`, `docs`, `build`, `ci`, or `chore`. If the task mixes several types, pick the one that matches its main goal.
2. Name the branch `<type>/<short-summary>`, where `<short-summary>` is 2 to 5 lowercase English words separated by hyphens that describe the essence of the change, for example `feat/add-rate-limiter` or `fix/null-session-on-logout`. Use only lowercase ASCII letters, digits, and hyphens in the summary. If the project defines its own branch naming convention (found in Preflight), it overrides this format.
3. Check that the name is free: `git branch --list <branch-name>` must be empty, and, if a remote exists, `git ls-remote --heads origin <branch-name>` must be empty. If the branch already exists, do not reuse or overwrite it: stop and ask the user.
4. Create the branch from the parent branch and switch to it: `git switch -c <branch-name>`.
5. Tell the user the branch name in one line, then continue without waiting for confirmation.

### 5. Implement

- Make the smallest change that satisfies all acceptance criteria and respects all constraints.
- Follow existing code style, structure, and patterns. Reuse existing helpers.
- Add or update tests for new behavior when the project has a test suite. Tests must cover the acceptance criteria.
- Do not refactor unrelated code, upgrade dependencies, or start the next task. If you notice other problems, mention them in the final report instead of fixing them.

### 6. Verify

Verification is mandatory. A task is not done until the evidence says so.

1. Run the project's own checks. Prefer commands defined in the task, then `CLAUDE.md`/`README`/`Makefile`/CI config, then language defaults. Run all that exist:
   - formatter and linter
   - type checker
   - unit and integration tests (the full suite, or at least every package affected by the change)
   - build
2. Go through the acceptance criteria one by one and confirm each with concrete evidence: a passing test, command output, or an observed behavior. Run the code when possible, do not just read it.
3. If anything fails, fix the cause and re-run. Do not weaken, skip, or delete tests, and do not disable linters to get green.
4. If you cannot make it pass after a reasonable effort, or a criterion cannot be verified in this environment, go to **Blocked tasks** below.

### 7. Mark the task as done

Only after verification passed completely:

1. Update the task in the PRD using the file's own convention (for example `"passes": true`, or `"status": "done"`).
2. Optionally append a short factual line to the task's `notes` field if the file already uses it (what was done, any caveat). Do not add new top-level fields.
3. Keep the diff minimal: change only that task's marker (and notes). Preserve key order, indentation, and trailing newline. Use `jq` with matching indentation or a precise text edit, and never rewrite the whole file from scratch.
4. Re-validate with `jq empty` and confirm with `git diff -- prd.json` that exactly the intended lines changed.

### 8. Commit to git

All commits are made in the feature branch created in step 4.

1. Review `git status` and `git diff`. Confirm that only files belonging to this task, plus `prd.json`, are changed. Remove stray artifacts (logs, build output, temp files) and never commit secrets.
2. Decide how to split the changes into commits. The goal is a readable Pull Request:
   - If the change is a single logical unit, make one commit for it.
   - If the change consists of several logically separate parts (for example, a preparatory refactoring, the new behavior, a migration, documentation), make one commit per part. Each commit must be understandable and reviewable on its own.
   - Tests go in the same commit as the code they cover.
   - Order the commits so that the project builds after each one.
   - Do not create more commits than needed: no "fix typo" or "address review" commits, and no splitting only to increase the commit count.
   - Each file goes entirely into one commit. Do not split a single file across several commits.
3. Create the code commits one by one. Stage files explicitly by path. Do not use `git add -A` or `git add .`. Do not stage `prd.json` in these commits.
4. Commit with a message following the repository's convention (check `git log --oneline -10`). If there is none, use the Conventional Commits specification. Every commit message must describe its own part of the change.
5. Make the PRD update (step 7) the **last, separate commit** in the branch. It contains only `prd.json` and nothing else. Use the repository's commit convention for the message; if there is none, use `chore(prd): mark <task id> as done`.
6. Let pre-commit hooks run. If a hook fails, fix the problem and create a new commit attempt. Never use `--no-verify`, `--amend` on already-pushed commits, or force options.
7. Confirm with `git status` (clean tree), `git log --oneline <parent-branch>..HEAD` (the list of commits in the branch), and `git log -1 --stat`.
8. Stay on the feature branch. Do NOT push, open a PR, or switch to another branch unless the user asked for it.

### 9. Report and stop

Reply to the user briefly:

- Task id and title.
- The feature branch name and the parent branch it was created from.
- What changed (files and behavior, a few lines).
- Verification results: which commands were run and their outcome, plus the status of each acceptance criterion.
- The list of commits in the branch (hash and message for each), including the final `prd.json` commit.
- The first unfinished task remaining in file order (id and title), so the user can run the skill again.

Do not start the next task automatically. Loop through several tasks only if the user explicitly asks for it, and in that case repeat steps 1 to 9 for each task, each with its own feature branch and its own commits.

## Blocked tasks

If the task cannot be completed (failing checks you cannot fix, missing credentials or services, unclear requirements, unmet dependency):

1. Do NOT mark the task as done.
2. Do NOT leave half-working code committed in the feature branch as if it were finished. Either revert your changes (`git restore`/`git checkout -- <files>`, only for files you changed), switch back to the parent branch, and delete the feature branch if it contains no commits (`git branch -d <branch-name>`), or, if the user prefers to keep the work, ask before committing it to the feature branch as a WIP and leaving it there. If the feature branch already contains commits, ask the user whether to keep or delete it. Never delete a branch without that confirmation when it contains commits.
3. If the PRD has a `notes` field, you may add one short line explaining the blocker, but only if the user agrees to a prd.json change in that case.
4. Report precisely what is blocking, what you tried, and what you need from the user.

## Rules summary

- One task per run: the task given by the `task-id` argument, or, if `task-id` is not given, the first unfinished task in file order.
- One feature branch per task, named `<type>/<short-summary>` (or per the project's convention), created from the parent branch. Never commit task changes to the parent branch.
- The task's own conditions are the source of truth. Do not exceed or reduce the scope.
- No "done" without passing verification and evidence for every acceptance criterion.
- Minimal, precise edits to `prd.json`.
- Logically related changes may be grouped into separate commits when it makes the Pull Request easier to read; otherwise a single commit. The `prd.json` update is always its own last commit.
- Explicit staging, meaningful commit messages, no `--no-verify`, no push unless asked.
- If unsure about requirements, about the parent branch, or about unrelated uncommitted changes, ask before acting.
