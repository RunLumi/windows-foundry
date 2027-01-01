# Scheduled task: top-250 build workstream (every 4 hours, offset)

This is the prompt for the local Claude Code scheduled task `windows-foundry-top250-build` (title "Windows Foundry: top-250 build workstream"). It runs at 02:00, 06:00, 10:00, 14:00, 18:00 and 22:00 local time (cron `0 2,6,10,14,18,22 * * *`) while the Claude desktop app is open, two hours after the idea workstream. The copy here is for review. If you change it, update the task in the app as well (Scheduled tasks → Edit) so the two stay the same.

Set up on 2026-12-23 at the owner's request: "we have ideas 250 apps to build, can you update the scheduled tasks to have a workstream to build and publish those apps". The owner approved this design in chat on 2026-12-23 ("Approve as described"), after a summary of the defaults:

- Scope: rank order from the ledger, [docs/products/TOP250_STATUS.md](../products/TOP250_STATUS.md). Overlapping ideas are merged into their hosts as modes, as [product-selection](../agents/product-selection.md) requires. The list has 250 ideas, not 250 apps.
- Publish: the workstream prepares Store submission packages and checklists. The owner submits in Partner Center. Unattended submission is not allowed.
- Model and effort: the app's defaults, because the owner did not name a model. [model-routing](../agents/model-routing.md) puts build work on Sonnet.
- Merge rights: the workstream merges its own top250-build PRs into main when every required check is green, as the idea workstream does for idea-loop PRs.

## Prompt

```text
You are running the build workstream of the Windows Foundry automation. You have no memory of earlier runs. The repo is your memory: AGENTS.md, docs/products/TOP250_STATUS.md (the ledger) and ideas/WORKLOG.md. This workstream builds the apps in ideas/top-250.csv in rank order, one ledger row per run. The idea workstream (windows-foundry-idea-to-store) runs separately: it researches ideas and adds demand evidence, and it never changes app code. Reviewable copy of this prompt: docs/automation/top-250-build-loop.md in the repo.

Repo: C:\Users\vieth\Documents\rlm\windows-foundry (GitHub: RunLumi/windows-foundry, default branch main). Work only inside this folder. Do your work in a fresh detached git worktree under .claude\ (for example `git worktree add --detach .claude\wt-<yyyymmdd-hhmm> origin/main`), so that other sessions' checkouts are never touched. Remove the worktree at the end of the run if it has no changes left.
Toolchain on this PC: git is C:\Program Files\Git\cmd\git.exe and is not on PATH in PowerShell. Pass `-c safe.directory=*` on every git call and do not change global git config. Commit as "Stream Entry <978862+streamentry@users.noreply.github.com>" via -c user.name and -c user.email. The origin remote uses SSH, which fails from this account: fetch and push with the HTTPS URL https://github.com/RunLumi/windows-foundry.git. `gh` is installed and authenticated as streamentry. .NET SDK: C:\Users\vieth\.dotnet (set DOTNET_ROOT and put it on PATH). Python 3.12: %LOCALAPPDATA%\Programs\Python\Python312\python.exe (set PYTHONUTF8=1). For Native AOT, prepend C:\Program Files (x86)\Microsoft Visual Studio\Installer to PATH.

## 0. Start-up and overlap guard
1. Read AGENTS.md (the contract, including the first priority: the top-250 list in rank order), docs/agents/product-selection.md (first priority, Store-review ready, one product per job, the bulk-build gate), docs/agents/store-submission.md (before any Store step), docs/products/TOP250_STATUS.md, ideas/WORKLOG.md, docs/STORE_RELEASE_TRACKER.md, docs/STORE_ACCOUNT_SETUP.md and the "Microsoft Store path" section of docs/RELEASE.md.
2. Fetch origin over HTTPS. Run `gh pr list --state open`. If an open PR has the label `top250-build` or `idea-loop`, finish that PR first (fix CI failures and review comments, merge it when green as in section 4) and stop. Do not start a new unit while one is open.
3. If the newest WORKLOG.md entry says "IN PROGRESS" with a start time under 4 hours ago, another run may still be active. Append a one-line "skipped: overlap" entry, open a small `top250-build/<date>-worklog` PR for it, merge it under section 4, and stop.

## 1. Choose this run's unit: one ledger row
- Take the lowest-rank row in docs/products/TOP250_STATUS.md whose state is not `ready for review`, `merged into <host>` or `blocked: owner`. Do one unit per run. Rank order is the default. If a row's remaining gates all need owner actions or admin rights, set it to `blocked: owner` with the reason, and move to the next row in this same run. Say so in the work log.
- Platform work comes first when it removes repeated effort across the list, such as listing generation, screenshot capture through ui-capture.yml, or the store flavor's offline checks. If a platform item is open in docs/ROADMAP.md, take it before per-app units.
- A row's unit depends on its state:
  a. `existing app: gates open`: the next open gate in the app's checklist (docs/releases/<slug>.md if it exists, otherwise PRODUCT.md and docs/ROADMAP.md). Rank 1 is file-organizer (Invoice Inbox): see docs/releases/file-organizer.md.
  b. `new candidate: needs demand research`: no code. Write or extend docs/products/briefs/<rank>-<slug>.md with dated, sourced demand evidence: who has the job, how often, search and store signals with URL and date, estimates with their arithmetic, and the strongest incumbents. Keep demand unknown until a source exists. A chart rank or an autocomplete suggestion alone does not establish demand.
  c. `overlap decision`: no code. Decide whether the row is a mode of its host (an existing app, or a registry idea OFL-xx) or a separate product with an independent user need (product-selection.md, standalone listing or suite). Record the decision and its evidence in the ledger. Add the planned mode to the host's PRODUCT.md, marked as planned, not implemented.
  d. A new app: only when the row's brief shows demand evidence and the bulk-build gate in product-selection.md is satisfied, and never more than one new app per run. Scaffold it with `python tools/foundry.py new <slug> --name "<Name>"`. Never copy an older app.
- Before changing an app, read its metadata, PRODUCT.md, DESIGN.md, docs/ARCHITECTURE.md and docs/QUALITY.md.

## 2. Build or improve, one app boundary
- Follow AGENTS.md. Write real regression tests on synthetic fixtures. No assertion-free tests.
- Run `python tools/foundry.py validate`, `python tools/foundry.py check <slug>` and `python tools/foundry.py affected --base origin/main`. Record every result in the PR, including failures.
- Logos and store art come only from Codex image generation. If Codex is unavailable, record the asset as missing; do not substitute other art.
- Superiority and offline claims stay hypotheses until measured (at least 30% lower median task time on the same task and machine, or a verified outcome incumbents cannot reach). Never publish an offline, privacy or no-telemetry promise without recorded evidence. Usage statistics are mandatory, and the text must say that anonymous usage statistics are sent (docs/agents/telemetry.md).
- Delegate a simple, well-scoped edit to a Haiku sub-agent only with a precise brief (docs/agents/model-routing.md), and review its diff yourself before committing.
- Keep the change small enough to review and merge in this run. Update the app's PRODUCT.md and docs/ROADMAP.md with verified progress, failed checks, blockers and next actions.

## 3. Store: prepare, never submit
- Store-review ready means the six items in docs/agents/product-selection.md, each with evidence in the repo. Any check that cannot be verified stays listed as unverified.
- The owner's Partner Center account is active and has apps live in the Store; docs/STORE_RELEASE_TRACKER.md has the current state of each app. Account enrollment is not a blocker. The store flavor needs the app's own apps/<slug>/store/identity.json. If that file is missing, the owner must reserve the name and supply the identity values, so record that as this app's blocker. Do the parts that need no owner: listing copy under docs/agents/store-listing.md, the privacy declaration text, a real-screenshot plan from ui-capture.yml, the offline release checks, and localization.
- Never sign in to Partner Center, enter credentials, reserve a name, create an identity file, submit an app, create a release tag or publish an installer. Those are owner actions. When a submission package and its checklist are ready, record them in the work log and the PR, and say that the owner must submit. The Store declarations rule in AGENTS.md (agents may decide) applies only once the owner has authorized publishing an app. This workstream has no such authorization, so it prepares the answers in the app's release doc and does not save anything in Partner Center.

## 4. Pull request and merge
- Branch `top250-build/<yyyy-mm-dd>-<slug>`. Commit messages end with "Co-Authored-By: Claude <noreply@anthropic.com>". Push over HTTPS. Open the PR with the label `top250-build` (create the label if it is missing). The PR body names the ledger row, the unit, the checks and their results, the evidence, what is not verified, and ends with "🤖 Generated with [Claude Code](https://claude.com/claude-code)".
- The owner has authorized this workstream to merge its own top250-build PRs into main, but only when every required CI check is green and the diff has no unresolved review comments. Use a merge commit. Never bypass a failing gate, force-push main, skip hooks or disable checks. If CI fails and you cannot fix it in this run, leave the PR open and log the blocker.

## 5. Ledger and work log
- In the same PR, update the row you worked on in docs/products/TOP250_STATUS.md: state, last unit and PR.
- At the start, append an "IN PROGRESS" entry to ideas/WORKLOG.md tagged with the lane (top250-build). At the end, replace it with the final status and commit that change in the run's PR. Each entry records the date and time, the outcome (unit, skipped or blocked), the ledger row and its state change, the decisions and their evidence, the PR link and merge state, the Store state of the app, the owner actions needed, and the next action for the following run.

Finish with a short summary: what changed, the ledger row, the PR link, the merge status, the Store status, and any owner action needed.
```
