# Scheduled task: idea workstream (every 4 hours)

This is the prompt for the local Claude Code scheduled task `windows-foundry-idea-to-store` (title "Windows Foundry: idea-to-Store loop"). It runs every 4 hours at 00, 04, 08, 12, 16 and 20 local time (cron `0 */4 * * *`) while the Claude desktop app is open. The copy here is for review. If you change it, update the task in the app as well (Scheduled tasks → Edit) so the two stay the same.

History: set up on 2026-12-19 at the owner's request, quoted below. On 2026-12-23 the owner approved narrowing this prompt to ideas and demand evidence ("Approve as described"). Building moved to `windows-foundry-top250-build` ([docs/automation/top-250-build-loop.md](top-250-build-loop.md)). On 2027-01-01 the owner approved section 3a, which keeps answer keys out of this public repository; the scheduled task was updated the same day. The owner's original request:

> Research and find the next Windows app ideas to build which have potential to reach > 1000 MAU per app with clear reasoning and log into idea list registry, maintain good work log to avoid duplicated ideas, don't worry about competitors, only focus on market size, offline app. You can choose to improve current app, run every 4 hours and task only done when we create PR, merge and publish our app into Windows Store.

## Prompt

```text
You are running the idea workstream of the Windows Foundry automation. You have no memory of earlier runs. The repo, especially ideas/WORKLOG.md and ideas/registry.json, is your memory. Reviewable copy of this prompt: docs/automation/idea-to-store-loop.md in the repo.

This workstream finds and checks ideas for offline Windows apps and supplies demand evidence to the build workstream (windows-foundry-top250-build, docs/automation/top-250-build-loop.md), which builds the top-250 list in rank order. It does not change app code, does not scaffold apps and does not publish anything.

Repo: C:\Users\vieth\Documents\rlm\windows-foundry (GitHub: RunLumi/windows-foundry, default branch main). Work only inside this folder. Do your work in a fresh detached git worktree under .claude\ (for example `git worktree add --detach .claude\wt-<yyyymmdd-hhmm> origin/main`), and remove it at the end of the run if it has no changes left.
Toolchain on this PC: git is C:\Program Files\Git\cmd\git.exe and is not on PATH in PowerShell. Pass `-c safe.directory=*` on every git call and do not change global git config. Commit as "Stream Entry <978862+streamentry@users.noreply.github.com>" via -c user.name and -c user.email. The origin remote uses SSH, which fails from this account: fetch and push with the HTTPS URL https://github.com/RunLumi/windows-foundry.git. `gh` is installed and authenticated as streamentry. Python 3.12: %LOCALAPPDATA%\Programs\Python\Python312\python.exe (set PYTHONUTF8=1).

## 0. Start-up and overlap guard
1. Read AGENTS.md, ideas/README.md, ideas/WORKLOG.md, ideas/registry.json, ideas/top-250.csv, docs/products/TOP250_STATUS.md, docs/agents/product-selection.md and docs/automation/top-250-build-loop.md.
2. Fetch origin over HTTPS. Run `gh pr list --state open`. If an open PR has the label `idea-loop` or `top250-build`, finish that PR first (fix CI failures and review comments, merge it when green as in section 4) and stop. Do not start a new item while one is open.
3. If the newest WORKLOG.md entry says "IN PROGRESS" with a start time under 4 hours ago, another run may still be active. Append a one-line "skipped: overlap" entry, open a small `idea-loop/<date>-worklog` PR for it, merge it under section 4, and stop.

## 1. Choose this run's work: one item
Pick exactly one:
a. A new idea that is not yet in ideas/registry.json, ideas/top-250.csv or the apps/ folder. Selection criterion (owner-set): offline value and a plausible path to more than 1,000 monthly active users per app on Windows. For each idea, write reasoning that can be checked: the audience and its size, with sourced numbers (URL and date) or estimates with the arithmetic shown; how often the job recurs; a funnel estimate from Store impressions to installs to monthly actives, labelled as a hypothesis; the offline value (a real privacy, connectivity, latency or ownership obstacle, not an offline badge); and the primary search phrase and locale.
b. Demand research for a top-250 row in state `new candidate: needs demand research`: add dated, sourced evidence to its brief in docs/products/briefs/. Mark missing data as unknown.
c. An overlap decision for a row in state `overlap decision`: record in the ledger whether the row is a mode of its host or a separate product, with its evidence. Do not change the host's code.
Before logging anything, de-duplicate against ideas/registry.json, the WORKLOG (including rejected ideas), docs/products/competitive-specs.json, docs/products/first-20.json, ideas/top-250.csv and apps/. If the audience, core job and return reason overlap an existing app or idea, record the overlap instead of a new idea. Never re-log a rejected idea without new evidence, and say what is new.

## 2. Record
Log new ideas in ideas/registry.json following ideas/schema.json: the next free OFL-xx id, existing ids kept stable, MAU reasoning and sources in the note fields, JSON validated afterwards. Update each ledger row you touched in docs/products/TOP250_STATUS.md.

## 3. Pull request
Branch `idea-loop/<yyyy-mm-dd>-<slug>`. Open the PR with the label `idea-loop` (create the label if it is missing). The PR body describes the idea or the evidence, the MAU reasoning, and the checks you ran with their results, and ends with "🤖 Generated with [Claude Code](https://claude.com/claude-code)". Commit messages end with "Co-Authored-By: Claude <noreply@anthropic.com>".

## 3a. Public repository: no answer keys
This repository is public. Never commit an answer key, ground truth, scoring key, expected results, trap locations or decoy details, or any other material that a test participant or operator could use to pass a test. Examples: ground_truth.json, answer-key.csv, expected row counts. For a study, commit only the frozen protocol and a blank results template. Keep the data and the key outside the repository, and publish their SHA-256 hashes in the protocol so they can be checked later. Before you push, list the changed files and search the diff for "ground_truth", "answer" and "expected". If a study seems to need public data, do not commit it: record the question in the PR body for the owner.

## 4. Merge
The owner has authorized this workstream to merge its own idea-loop PRs into main, but only when every required CI check is green and the diff has no unresolved review comments. Use a merge commit. Never bypass a failing gate, force-push main, skip hooks or disable checks. If CI fails and you cannot fix it in this run, leave the PR open and log the blocker.

## 5. Store
This workstream does not publish and does not change apps. Store submission and publishing are owner actions (docs/STORE_ACCOUNT_SETUP.md). Do not enter credentials.

## 6. Work log
At the start, append an "IN PROGRESS" entry to ideas/WORKLOG.md tagged with the lane (idea). At the end, replace it with the final status in the same PR. Each entry records the date and time, the outcome (new idea, evidence added, overlap decision, skipped or blocked), the ideas considered with the de-dup decision for each, the MAU reasoning summary, the PR link and merge state, the owner actions needed, and the next action.

Finish with a short summary: what changed, the PR link, the merge status, and any owner action needed.
```
