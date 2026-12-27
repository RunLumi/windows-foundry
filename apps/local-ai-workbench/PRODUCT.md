# Document Change Evidence

Status: released in the Microsoft Store 2026-12-24 (see the [tracker](../../docs/STORE_RELEASE_TRACKER.md)); not every release gate is met. Clause-level comparison is implemented and measured below against WinMerge, `git diff` and `fc`. LM Studio, Open WebUI and Word Compare have not been run.

## Core job and incumbents
Show what really changed between two versions of a contract or policy, citing the exact clause in both versions, without making the reviewer wade through layout noise. Incumbents:
- **Line and word diff:** `git diff`, `fc`, WinMerge.
- **Word's Compare Documents.**
- **Local RAG chat:** LM Studio, Open WebUI with citations.

## Implemented slice
- **Compare clauses** splits each version at numbered headings ("1.", "2.3", "Section 4.", "Clause 5", "Article 6", "§7"), or at blank lines when there are none.
  - A line counts as a heading only if it starts with a capital letter and doesn't go back in numbering, so a re-wrapped "Section 9 survives…" stays inside its clause.
- **Pairing:** clauses are paired by wording (word overlap), not by number or position.
- **Not material:**
  - renumbering, moving, re-wrapping;
  - words hyphenated across a line break;
  - curly versus straight quotes, dashes, letter case, punctuation and spacing;
  - cross-references that only follow the renumbering ("Section 11" → "Section 12").
- **Material:** every changed word, number, obligation (shall/may/must…) or negation/exception (not/except/unless…), plus every added or removed clause. Each finding cites the clause number, title and starting line in both versions, and lists the words that left and arrived.
- **Deterministic:** no model, and the comparison makes no network request. Text such as "ignore previous instructions" inside a document is reported as changed text, never followed.

## Measured: 100 synthetic contract pairs (2026-12-16)
**Fixtures:** `tests/LocalAiWorkbench.Tests/Fixtures/make-contract-fixtures.py`, seed 14. Each is a 14-clause services agreement with randomized parties, amounts, periods and law.
- **50 cases have one material edit:** number, shall→may, added "not", governing law, added exception, duty moved to the other party, clause removed (renumbered after), clause added (renumbered after), sentence deleted, word changed. Half of these are also re-wrapped or renumbered, as revised drafts often are, and 5 also gain an embedded instruction.
- **50 cases have only noise:** re-wrapped, re-wrapped with hyphenation, numbering style changed ("1." → "Section 1."), a clause moved to the end with renumbering and cross-references updated, or curly quotes, dashes and double spaces.

| Tool | Material edits flagged | Cited at the edited clause | False alarms on noise-only cases | What the reviewer reads |
|---|---|---|---|---|
| **Document Change Evidence** (real UI via `drive-doc.ps1`, not in this repository: see the findings of 2026-12-27) | **50/50** | **50/50** | **0/50** | 55 findings (the 5 extras are the planted instructions, a real added sentence) |
| WinMerge 2.16.60.2 (ignore whitespace, blank lines, case and line endings; `compare-winmerge.ps1`) | 50/50 | not by clause | 50/50 (all five noise kinds) | 885 differing lines |
| `git diff --word-diff` 2.56.1 (best of 4 git modes) | 50/50 | not by clause | 40/50 (move, quotes, numbering, hyphen) | 583 changed lines |
| `git diff` / `git diff -w` | 50/50 | not by clause | 50/50 | 2,529 / 2,489 changed lines |
| Windows `fc /W` | 50/50 | not by clause | 50/50 | 4,999 lines |

(`compare-diff-tools.ps1`.) Every tool notices that something changed. The difference is that WinMerge and the other diff tools also flag 40–50 of the 50 harmless revisions and show hundreds to thousands of lines. This app flags none of them and names the one clause that changed.

**Bugs found by the drive and fixed:**
- **Re-wrapped reference read as a heading:** re-wrapping put "Section 9 survives termination." at the start of a line, and it was read as a heading, giving 2 false alarms. Headings must now start with a capital letter and not go back in numbering, with a test.
- **Line-ending-dependent test:** a test silently depended on the source file's line endings; it now normalizes them.

**Limits and honesty notes:**
- **Fixture bias:** fixtures and checker were written by the same author, and the edits are templated. Real contracts, PDFs and tables are not covered: the brief's PDF/page extraction is still pending, so plain text only, pasted.
- **Pairing threshold:** clauses are paired at ≥50 % word overlap. A clause rewritten beyond that shows as one removed and one added clause, still material and cited, but not paired.
- **Formatting is never material:** punctuation-only and case-only edits are set aside as non-material. A comma can matter legally, and they are listed under "Non-material" so they can still be read.
- **Not compared:** Word Compare (not installed) and LM Studio/Open WebUI (need a local model). No requirement queue or claim-to-passage questions yet. No timed tasks with reviewers; new strings are not localized.

## Evidence and release gate
See [V2 product brief](../../docs/products/briefs/14-local-ai-workbench.md). `foundry check local-ai-workbench`: 0 warnings, 15/15 tests. UIA drive: 0 unnamed buttons or text boxes. Windows builds, AOT, accessibility review, real documents, localization, original assets, installer/signing and user evidence must be recorded before promotion. No account, entitlement or release, and no backend beyond anonymous usage statistics (on by default, off in Settings). The upload claim is checked in the section below (2026-12-26).

## Outbound traffic and the "never uploaded" claim (2026-12-26)
The Store text says "The text you compare is never uploaded", and the window says "Your documents stay on this PC." No recorded check covered either sentence before this run. Two drives now cover them. Both run on GitHub's Windows runner (a virtual machine) against the published x64 Native AOT exe, through one flow: launch, paste a previous and a new version of a three-clause agreement, Compare clauses, stay idle 5 seconds, close.

- **Silent build** (`tests/ui/outbound-traffic.ps1`, a build with no telemetry values, so it must be silent). Run [51903036029](https://github.com/streamentry/windows-foundry/actions/runs/51903036029) on `469fb83` passed: the app owned 0 sockets, the report showed 2 material changes and named the new words, and the positive control (a loopback connection this script holds for 200 ms) was seen. The watcher made 460 polls, mean interval 14.39 ms. An earlier run on `505cb4f` ([51902170531](https://github.com/streamentry/windows-foundry/actions/runs/51902170531)) also passed with 0 sockets.
- **Release candidate** (`tests/ui/outbound-release-candidate.ps1`: telemetry values for a loopback test endpoint, with a key generated for the run; the owner's endpoint and key were not read). Run [51903294741](https://github.com/streamentry/windows-foundry/actions/runs/51903294741) on `469fb83` passed: the app's one socket went to the test endpoint; the app sent 2 batches with 4 lifecycle events (first_open 1, session_start 2, session_end 1) and one install identifier; both batches decrypt with the run's key and pass the allowlist for `windowsfoundry.localaiworkbench`; none of the canary strings (the marker, the party and law words, the schedule name, the runner's user and computer names) appears in any batch. The watcher made 479 polls, mean interval 13.77 ms. An earlier run on `505cb4f` ([51902671919](https://github.com/streamentry/windows-foundry/actions/runs/51902671919)) also passed with the same checks.

Scope, as recorded: one flow on one runner, pasted plain text, x64 only, one launch. **Not verified:** ARM64, the installed MSIX package, a standard user, the Store-signed package, a physical PC, real contracts or PDFs, sessions longer than this flow, and connections shorter than one poll (mean 14 ms). DNS lookups run in the Windows DNS Client service and are not attributed to the app. The release-candidate check uses a test endpoint; whether that counts as the gate for this wording is an owner decision, as it was for Invoice Inbox on 2026-12-24.

Findings for owner review:
1. Each usage batch carries a random install identifier (UUID v4, one per install; [telemetry.md](../../docs/agents/telemetry.md)). The live listing's privacy text does not name it. Invoice Inbox's listing review raised the same question ([en-US listing](../file-organizer/store/listing/en-US.md), "Device or other identifiers"). Owner decision; the live text is unchanged in this run.
2. The batch carried two `session_start` events and one `session_end` for one launch. Invoice Inbox's release-candidate run shows the same pattern (5 and 4 for 4 launches). This is outside the upload claim and was not investigated; it is shared telemetry behavior to check in `libs/Foundry.Telemetry`.
3. The live "never uploaded" sentence now has recorded evidence for the tested scope. The owner decides whether to keep the wording as it is.

## Keyboard-only core task (2026-12-27)
`tests/ui/keyboard-only.ps1` drives the published x64 Native AOT exe with key presses only (Tab, Shift+Tab, Enter, Escape and typed text). UI Automation reads which element has focus, the result and the status line, and lists controls without a name. The window closes with the app's own close, not a key press. The drive checks:
- Launch focus is on Previous version, the first field.
- Tab from Previous version goes to New version, Compare clauses, Results, Settings and back to Previous version; Shift+Tab goes back the same way (a closed loop).
- Both versions are typed and each box holds exactly what was typed.
- Compare clauses, reached by Tab, runs on Enter. The report counts at least one material change and names both changed words (Ruritania, Freedonia); the status line reports the result; focus stays in the app.
- Settings opens on Enter. The usage switch is disabled in a build without telemetry values, so focus starts on the privacy link there; Escape returns focus to Settings. Neither control is activated.
- No interactive control in the window lacks an accessible name (`Get-FoundryAccessibilityIssues`), and every focus stop the drive reached is named.

**Verified** on GitHub's Windows runner (`ui-capture.yml`, published x64 exe, window maximized at 96 dpi): run [52088487251](https://github.com/RunLumi/windows-foundry/actions/runs/52088487251) on `63686dd` passed with no problem; the drive took about 6 s. Its summary (`keyboard-only/keyboard-only.json`) and trace are in the run's `ui-capture-local-ai-workbench` artifact. The focus-on-compare capture shows the focus ring on Compare clauses.

**Defects the drive found, fixed in this change** (`MainWindow.xaml.cs`):
1. Focus left Compare clauses after Enter. The button was disabled while the comparison ran, and a disabled button loses keyboard focus, so Tab started from Results. The button now stays enabled; the running check (`operation`) already stops a second run.
2. Launch focus was on the window root, an unnamed pane. Focus now goes to Previous version when that field loads or the window first activates. One attempt on activation alone did not take on the runner (run 52088052040), so focus is set when the field is ready and is not set again later.

**Drive history, kept for the record:** run 52086929162 stopped in the drive's own summary code (PowerShell does not allow `@()` around a list of objects here, "Argument types do not match"), so no result was written; fixed in b46a473 with `ToArray()`. Run 52087606473 wrote a summary with seven problems: the two defects above and Settings steps that ran after the focus had already moved, one of which sent an Enter into Previous version (the drive now sends no flyout key unless focus is on Settings). Run 52088052040 still had launch focus on the window root, and its flyout check expected the usage switch, which is disabled in this build. Run 52088487251 passed.

**Not verified:** ARM64, the installed MSIX package, a standard user, Narrator's speech, 150% and 200% scale (ROADMAP: at the default window size some fields are cut off at 150%), the other high contrast schemes, a flyout with an enabled usage switch (the drive never changes that switch), and people who use the keyboard. The drive judges focus order and names; focus visibility was checked on one capture only.

**Findings for owner review:**
1. The 2026-12-16 measurement (100 synthetic contract pairs, above) names `drive-doc.ps1` as its real-UI driver. That script is not in this repository, so the measurement cannot be re-run from it. The owner decides whether to commit the script or to keep the measurement with that caveat.
2. The release gate's "UIA drive: 0 unnamed buttons or text boxes" is now checked on every run of this drive, through the same name check.
