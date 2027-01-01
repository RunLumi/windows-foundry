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

**Not verified:** ARM64, the installed MSIX package, a standard user, Narrator's speech, 200% scale, the other high contrast schemes, a flyout with an enabled usage switch (the drive never changes that switch), and people who use the keyboard. 150% scale passes the same drive with the window maximized (run 52114864436, see the last section). The drive judges focus order and names; focus visibility was checked on one capture only.

**Findings for owner review:**
1. The 2026-12-16 measurement (100 synthetic contract pairs, above) names `drive-doc.ps1` as its real-UI driver. That script is not in this repository, so the measurement cannot be re-run from it. The owner decides whether to commit the script or to keep the measurement with that caveat.
2. The release gate's "UIA drive: 0 unnamed buttons or text boxes" is now checked on every run of this drive, through the same name check.

## Default window size and 150% scale (2026-12-27)
ROADMAP (Platform) lists this app among those whose fields are cut off at the default window size, seen at 150%. `tests/ui/default-window.ps1` measures that with UI Automation geometry and the window's DWM frame, without resizing the window or pressing keys. `tests/ui/dpi-scale-gates.ps1` runs it at 100% and 150% on a 1920 x 1080 display, and runs the keyboard drive at 150%. A pass needs:
- Settings, Compare clauses, Cancel and the status line fully inside the window (2 px tolerance);
- the Results box at least 80 DIPs tall inside the window;
- the fields panel (the scroll viewer around Previous version and New version) at least 110 DIPs tall inside the window, so one field with its header is visible without scrolling;
- the app reports 96 x scale / 100 dpi on its launch capture.

**Before the fix** (run [52114270080](https://github.com/RunLumi/windows-foundry/actions/runs/52114270080), commit 3239703, app code unchanged):
- 100%: window 1426 x 746 DIPs; fields panel 162 DIPs; Results 324 DIPs; passed.
- 150%: window 948 x 484 DIPs at 144 dpi; fields panel 75 DIPs, so the first field's box was cut off at its bottom edge; failed. The window had about the same physical size at both scales (1426 x 746 px at 100%, 1422 x 726 px at 150%), so at 150% the same layout had fewer DIPs.

**The fix** (`MainWindow.xaml.cs`, commit 87a3972): the window opens at 960 x 660 DIPs, scaled to its DPI, clamped to the work area and centered in it. The XAML layout is unchanged.

**After the fix** (run [52114864436](https://github.com/RunLumi/windows-foundry/actions/runs/52114864436), the same app code as 87a3972; `dpi-scale-gates.ps1` exit 0):
- 100%: window 946 x 653 DIPs (visible frame); fields panel 131 DIPs; Results 262 DIPs; passed.
- 150%: window 948 x 654 DIPs at 144 dpi; fields panel 132 DIPs; Results 263 DIPs; Settings, Compare clauses, Cancel and the status line inside the window; passed.
- Keyboard-only core task at 150%, maximized, same run: passed with 0 problems (focus order, Compare clauses on Enter, the Settings flyout, every control named).

**Owner decision, not made here:** at the default size the first field (Previous version) is whole at 100% and 150%. The second field (New version) is reached by scrolling, as it was at 100% before this change. Showing both fields whole without scrolling would need about 212 DIPs for the fields row (two fields with headers), which at a 1:1 split with Results is about 683 DIPs of window height at 150%. That is taller than the 672 DIPs of work area on a 1920 x 1080 screen at 150% (the taskbar takes 72 px), so it would need smaller boxes or a layout change. That is a design decision for the owner.

**Not verified:** a screen shorter than the 1080 px used here (the window is clamped to the work area, so the fields panel can be shorter than 110 DIPs; not measured); 200% scale (the runner's 1920 x 1080 mode allows 175% at most); light, dark and high contrast at 150% (the gate covers the default size only); ARM64; the installed MSIX package; a standard user; Narrator. The live Store version (1.0.0) does not include this change; a new package needs owner authorization.

## Light, dark and high contrast at the default window size (2026-12-28)
`tests/ui/themes.ps1` (new) drives the published x64 Native AOT exe at its default window size in six modes: Light, Dark, and each of Windows' four high contrast schemes (High Contrast Black, High Contrast White, High Contrast #1 and High Contrast #2). `tests/ui/dpi-scale-gates.ps1` runs it at 100% (`themes-100`) and at 150% (`themes-150`) on a 1920 x 1080 display, beside the default-window and keyboard gates. In every mode it checks:
- the app reports 96 x scale / 100 dpi;
- the window's visible frame (DWM) lies inside the work area;
- Settings, Compare clauses, Cancel and the status line lie inside the window;
- the fields panel is not scrolled, and Previous version is whole inside the panel and the window, at launch and after a line is typed into it (a box shorter than its 80 DIP minimum counts as clipped);
- focus is in Previous version at launch and after typing, and no interactive control lacks an accessible name;
- Light and Dark: the window follows the theme (median luminance above 0.75 in Light, below 0.25 in Dark);
- high contrast: the scheme applied (the window and window text system colours equal the scheme's theme file), and the window has no off-palette pixels and no filled areas in another colour above 0.5%.

The drive types only into Previous version. An earlier draft also typed into New version, which moved focus there and scrolled the fields panel: in the 150% light capture Previous version was partly out of view, and the containment check still passed (run [52144249880](https://github.com/RunLumi/windows-foundry/actions/runs/52144249880), head 3ad4b36). The check now measures at launch and after typing, and fails on a scrolled panel.

**Verified** on GitHub's Windows runner (`ui-capture.yml`, dispatched with `dpi-scale-gates.ps1`, published x64 exe, head 8024f49): run [52144929128](https://github.com/RunLumi/windows-foundry/actions/runs/52144929128) passed all five gates, including both theme gates, in 103 s. Measured in DIP (the window is the DWM frame):
- 100%: the Light and Dark windows measure 946 x 653, the high contrast windows 960 x 660. Previous version is 107 DIP tall, from 333 to 440; the fields panel runs from 333 to 464 (131 DIP). Not scrolled at launch or after typing.
- 150%: the Light and Dark windows measure 948 x 654, the high contrast windows 960 x 660. Previous version is 106.6 DIP tall, from 150.7 to 257.3; the fields panel runs from 150.7 to 282.7 (132 DIP). Not scrolled.
- Light median luminance 1.0; Dark 0.059.
- High contrast, both scales: every scheme applied; off-palette pixels are 0.02% of the window (limit 0.5%); filled areas in another colour are 0% at 100% and 0.001% at 150% (14 pixels of #FAFAFA).
- Launch focus and focus after typing: Previous version in all six modes at both scales; no control without an accessible name.

**Not verified:** 200% scale (the runner's 1920 x 1080 mode allows 175% at most); a screen shorter than 1080 px; Narrator; ARM64; the installed MSIX package; a standard user; people who use high contrast. The live Store version (1.0.0) does not include this change; a new package needs owner authorization.

**Findings for owner review:**
1. At the default size New version is reached by scrolling: its header shows, but its box is below the visible part of the fields panel at both scales (the 150% light capture shows it). This is the 2026-12-27 layout decision, which this drive does not change.
2. In High Contrast Black some text sits on a gray box that the window does not have: the title, the description, the field labels, the Results label and the status line (150% capture). The text stays readable, and the palette check passes because the gray is the system window colour (#202020). The app's XAML and code set no background on these elements (searched 2026-12-29), so the boxes come from WinUI's default styles or the framework in high contrast; see the section below.
3. `file-organizer`'s `tests/ui/themes.ps1` keeps its own copy of the high contrast helpers. `tools/uitest/FoundryContrast.psm1` is the shared copy used here; moving that drive onto it is a separate change.

## Text behind the labels in the high contrast schemes (2026-12-29)
`tests/ui/text-background.ps1` (new, report only) runs `themes.ps1 -TextBackground` on the published x64 exe at 1920 x 1080 and 100%, at the default window size, on the window image saved after one line is typed into Previous version. `themes.ps1` gains the `-TextBackground` switch; its gates are unchanged. The shared `FoundryContrast.psm1` gains `Test-FoundryTextBackgroundSelfTest`, which the drive runs first: `Get-FoundryTextBackground` on a synthetic image with known values (gray #808080 behind white at 3.95:1; black behind white at 21:1). It passed.

**Verified** on GitHub's Windows runner (`ui-capture.yml`, drive `apps/local-ai-workbench/tests/ui/text-background.ps1`, head b2fc43a): run [52529095810](https://github.com/RunLumi/windows-foundry/actions/runs/52529095810) passed with exit 0: the self-test, the `themes.ps1` gates in all six modes, and a measurement in each high contrast scheme. The element boxes come from UI Automation; Source is `element` on every row, because UI Automation gave no text-line boxes for these labels.

| Scheme | Box behind the text | Text | Ratio |
| --- | --- | --- | ---: |
| High Contrast Black | #202020 | #FFFFFF | 16.29:1 |
| High Contrast #1 | #2D3236 | #FFFFFF | 12.95:1 |
| High Contrast White | #FFFAEF | #3D3D3D | 10.43:1 |
| High Contrast #2 | none (the page is #000000) | #FFFFFF | 21:1 |

In the three schemes with a box, six of the seven elements (the title, Previous version, New version, Compare clauses, Results and the status line) sit on that colour and measure the ratio above. The lowest of these clean measures is 10.43:1.

**The description row is not a measurement.** Its element box (840 x 38 px) includes the black page between and beside its two text lines. The helper takes the most common colour that contrasts with the box colour as the text, so it read the page as text: 1.29:1 in High Contrast Black and 1.62:1 in #1 (black "text"), and 20.17:1 in White (black "text"). The pixels show the real text: in High Contrast Black the description's box holds 21,626 pixels of #202020, 4,568 of #000000 (the page) and 907 of #FFFFFF, and the capture shows white text on the gray boxes, readable. The three rows are not quoted. On the same box and text colours as the labels the description would measure 16.29:1 (Black) and 12.95:1 (#1); in White its text is probably the labels' #3D3D3D, so 10.43:1. Neither value is measured as such. **Corrected 2026-12-30:** the helper now reports this black area as a region and does not measure the row (see the 2026-12-30 section).

**Source of the boxes.** The app's XAML and code set no background or brush on these elements (searched 2026-12-29: `MainWindow.xaml` sets none, `App.xaml` holds only the WinUI controls resources, and no file in the app's folder sets `Background` or `Brush`). The boxes are therefore drawn by WinUI's default styles or the framework in high contrast. Which one was not identified.

**Not verified:** Light and Dark text (not measured); 200% scale; Narrator; ARM64; the installed package; the helper's text choice next to a page, which is not fixed. Command Doctor's text numbers of 2026-12-29 (`apps/path-lens/PRODUCT.md`) come from the same helper and may carry the same artefact where a box includes page pixels; they were not re-checked here.

**Owner decision, not made here:** whether the boxes behind the text in High Contrast Black, #1 and White are wanted (one decision for this app and Command Doctor). Legibility is not the question: the clean measures are 10.43:1 or better.

**Done 2026-12-30** (see the next section): the helper reports a page region instead of choosing text in it, and an element with a region is not measured.

Evidence: non-public entries in `evidence.json` (2026-12-29 and 2026-12-30).

## Text behind the labels, page region not measured (2026-12-30)
The shared helper (`tools/uitest/FoundryContrast.psm1`, `Get-FoundryTextBackground`) now reports a `Region` where an element's box holds a large area of one colour that glyphs do not make, such as the black page gap in the description row. An element with a region is not measured: `Text` and `Ratio` are null, and `RegionPixels` counts the area. The self-test has a third element with a black region on gray, which the helper must report and not measure. The previous helper reads that element as black text at 5.32:1 on the same image.

What was wrong: the 2026-12-29 description row was read as black text (1.29:1, 1.62:1 and 20.17:1). A first fix, which took the system Window colour as the page, was wrong and is not quoted: in High Contrast Black the Window colour is the gray label box (#202020, `hcblack.theme`), so the boxes were excluded and the title read 1.33:1 (run [52720070790](https://github.com/RunLumi/windows-foundry/actions/runs/52720070790), a failed check).

**Verified** on GitHub's Windows runner (`ui-capture.yml`, drive `apps/local-ai-workbench/tests/ui/text-background.ps1`, head b68aeba): run [52721244194](https://github.com/RunLumi/windows-foundry/actions/runs/52721244194) passed with exit 0: the self-test, the `themes.ps1` gates in all six modes, and a measurement in each high contrast scheme.

| Scheme | Label box | Labels (Previous version, New version, Compare clauses, Results, status line) | Title | Description row |
| --- | --- | --- | --- | --- |
| High Contrast Black | #202020 | #FFFFFF, 16.29:1 | 16.29:1 | not measured (black region, 4,568 px) |
| High Contrast #1 | #2D3236 | #FFFFFF, 12.95:1 | 12.95:1 | not measured (black region) |
| High Contrast White | #FFFAEF | #3D3D3D, 10.43:1 | 10.43:1 | not measured (black region) |
| High Contrast #2 | none (page #000000) | #FFFFFF, 21:1 | 21:1 | #FFFFFF on #000000, 21:1 (no region) |

The labels and the title sit on the scheme's own box colour, so the lowest measured ratio is 10.43:1 (High Contrast White). The description row's box holds a black region in the three schemes with a box, so its text is not measured there; in High Contrast #2, with no box, it measures 21:1. The 2026-12-29 numbers for the labels stand. The description row's 2026-12-29 numbers were wrong and are withdrawn.

Limits (as of 2026-12-30; the rule changed on 2026-12-31, see the section below): a region is a colour, other than the background, whose pixels lie mostly in blobs (4-connected runs of one colour) of at least 2% of the ink box and at least 100 pixels. A region made of glyph-sized pieces is not detected. Light and Dark text, 200% scale, Narrator, ARM64 and the installed package are not measured here. The boxes behind the text in High Contrast Black, #1 and White remain the owner's decision (the same question as Command Doctor's): legibility is not the question, the lowest measured ratio being 10.43:1.

## Text behind the labels after the helper's region rule change (2026-12-31)
The shared helper's region rule changed in `tools/uitest/FoundryContrast.psm1` (PR 161). The description row keeps its black region in the three schemes with a box: the region is one blob of 4,568 px. A draft of the rule that counted solid blobs only measured that region as text (1.29:1 in High Contrast Black, in a local replay of the saved captures); the rule that shipped does not. Run [52939822145](https://github.com/RunLumi/windows-foundry/actions/runs/52939822145), `ui-capture.yml` with `drive=apps/local-ai-workbench/tests/ui/text-background.ps1`, on head 27055a1: conclusion success, and its 28 rows are identical to run [52721244194](https://github.com/RunLumi/windows-foundry/actions/runs/52721244194). Report only; no app code changed.

## Installed package: text behind the labels (2026-12-31)
`tests/ui/text-background.ps1` and `themes.ps1` now take `-AppUserModelId` (empty by default, so the published-exe run is unchanged). `tools/msix-smoke.ps1 -Drive` passes it, so `msix-package.yml` runs the drive on the installed test packages: 1.0.0 installed, the 1.0.1 update, then uninstall.

**Verified** on GitHub's runners:
- Installed x64 test package, `msix-package.yml` on head 963a828, run [52878401141](https://github.com/RunLumi/windows-foundry/actions/runs/52878401141): the drive passed (exit 0): the self-test, the `themes.ps1` gates in all six modes, and a measurement in each high contrast scheme. Install, the in-place update and uninstall passed. Its artifact `msix-test-local-ai-workbench-1.0.0-win-x64` holds `drive/text-background.md`, with the same numbers as the published run: the labels and the title measure 16.29:1 (High Contrast Black), 10.43:1 (White), 12.95:1 (#1) and 21:1 (#2), with 0 elements below 4.5:1. The description row is not measured where a box sits, as before.
- Installed x64 test package on head 55cd5ab, run [52877390199](https://github.com/RunLumi/windows-foundry/actions/runs/52877390199): the same drive passed.
- Published exe, `ui-capture.yml` on head 963a828, run [52878405611](https://github.com/RunLumi/windows-foundry/actions/runs/52878405611): passed, with the same numbers as run 52721244194 above.

**Not verified: the installed ARM64 package.** In both ARM64 runs (52877390199 and 52878401141) the drive stopped at its first mode: "The app window is not in the foreground; refusing to send keys to another program". The foreground belonged to the first-run shell surfaces of the windows-11-arm image: a Shell_OOBEProxy window (asked to close), a WWAHost process (stopped), then the Search flyout (SearchHost) and, in the next modes, the Start menu (StartMenuExperienceHost). The shared recovery in `tools/uitest/FoundryUi.psm1` now also stops SearchHost (run 52878401141 shows "stopped SearchHost"); the app still did not come forward, so that change is kept as a partial recovery with no proven ARM64 effect. The cause is not established. Runner decision for the owner: finish the first-run setup on the image, or wait for the shell to be idle before a drive.

**Open:** the owner's decision on the boxes (the labels sit on the scheme's Window colour box in High Contrast Black, White and #1, drawn by WinUI); Narrator; 200% scale. The ARM64 installed run passes since 2027-01-01 (next section).

## Installed packages, x64 and ARM64: keyboard and text behind the labels (2027-01-01)
`tests/ui/keyboard-only.ps1` now takes `-AppUserModelId` too, so `msix-package.yml` runs it and `text-background.ps1` on the installed test packages. Tests only; no app code changed.

**Verified** on GitHub's `windows-2025` (x64) and `windows-11-arm` (ARM64) runners, run [53015152369](https://github.com/RunLumi/windows-foundry/actions/runs/53015152369) on head f12835c. The ARM64 job ran twice on the same packages and passed both times.
- Keyboard-only core task: passes on both packages. Launch focus is on Previous version; the Tab order is the same closed loop as on the published exe, forward and back; the typed versions compare to 2 material changes with both changed words named; Settings opens and closes with focus back on Settings; no control lacks a name; the app closes.
- Text behind the labels: all six `themes.ps1` modes pass. The labels and the title measure 16.29:1 (High Contrast Black), 10.43:1 (White), 12.95:1 (#1) and 21:1 (#2) on both packages, the same as the published exe. No measured element is below 4.5:1. The description row is not measured where a box sits, as before.
- Install, the in-place update from test version 0.1.0 to 0.1.1 and uninstall pass on both.
- The published x64 exe still passes both drives (runs [53011285118](https://github.com/RunLumi/windows-foundry/actions/runs/53011285118) and [53015157046](https://github.com/RunLumi/windows-foundry/actions/runs/53015157046)).

**What had blocked ARM64.** Windows shell windows on the runner image took the foreground; it was not an app defect. The shared helper now sends Escape to an open Search flyout or Start menu, and prints each recovery. In all three ARM64 runs that print them, a first-run window, then WWAHost, then the Search flyout were cleared before the first key.

**Failed run, kept for the record:** run [53012938571](https://github.com/RunLumi/windows-foundry/actions/runs/53012938571) (head e6acf76) passed the keyboard drive on ARM64 and then failed text-background in High Contrast #2, because the image's own `wsl.exe` console held the foreground. The helper now minimizes that console. Neither that step nor the Start menu step had to act in the later passing runs, so their effect is not proven.

**Focus-loss drill:** on CI the keyboard drive lets the taskbar take the foreground once and must return to Previous version; it does on all three builds. A focus loss to another program is listed in `focusLeftApp` and recovered. Focus that no program holds, or that is on the wrong control, still fails.

**Not verified:** Narrator; 200% scale; the 150% gates on the installed packages (run since, see the last section); a standard user; an enabled usage switch in the flyout (the test build has no telemetry values); a physical ARM64 PC; the Store-signed package. The live Store version (1.0.0) predates the focus and window-size fixes; a new package needs the owner's authorization.

## Outbound traffic on the installed packages, x64 and ARM64 (2027-01-01)
`tests/ui/outbound-traffic.ps1` now takes `-AppUserModelId`, so `msix-package.yml` runs the silent-build check against the installed test packages. The shared watcher (`tools/uitest/FoundryNetwork.psm1`) gains `Watch-FoundryAllProcesses`: a shell-activated package has no process id before it starts, so every process is recorded from before the launch and the app's own sockets are kept. The positive control uses the same mode. Tests only; no app code changed.

**Verified** on GitHub's runners, head fc32903, same flow as 2026-12-26 (paste two versions, Compare clauses, idle 5 seconds, close):
- Installed x64 and ARM64 test packages (`windows-2025` and `windows-11-arm`), run [53023295445](https://github.com/RunLumi/windows-foundry/actions/runs/53023295445): the app owned **0 sockets** on both, the report showed 2 material changes and named the new words, and the positive control was seen. Watcher: 531 polls, mean interval 13.72 ms (x64); 481 polls, 16.01 ms (ARM64). Install, the in-place update from test version 0.1.0 to 0.1.1 and uninstall pass.
- Published x64 exe, silent build, run [53023823197](https://github.com/RunLumi/windows-foundry/actions/runs/53023823197): 0 sockets (477 polls, 13.69 ms).
- Published x64 release candidate (loopback test endpoint), which runs the same script, run [53023303958](https://github.com/RunLumi/windows-foundry/actions/runs/53023303958): one socket, to the test endpoint; 2 batches, 4 events, one install id; all checks pass.

**Not verified:** a standard user; the Store-signed package; a physical PC; a release-candidate check on an installed package (test packages carry no telemetry values); real contracts or PDFs; longer sessions; connections shorter than one poll. DNS lookups run in the Windows DNS Client service and are not attributed to the app.

## Installed packages, x64 and ARM64: scale and theme gates (2027-01-01)
`tests/ui/default-window.ps1` and `tests/ui/dpi-scale-gates.ps1` now take `-AppUserModelId` (empty by default, so the published-exe run is unchanged), so `msix-package.yml` runs all five scale gates on the installed test packages. Tests only; no app code changed.

**Verified** on GitHub's runners (head of branch `top250-build/2027-01-01-local-ai-workbench-scale`):
- Installed x64 (`windows-2025`) and ARM64 (`windows-11-arm`) test packages, `msix-package.yml` run [53053678563](https://github.com/RunLumi/windows-foundry/actions/runs/53053678563): `default-window-100`, `themes-100`, `default-window-150`, `keyboard-only-150` and `themes-150` pass on both (drive exit 0). The launch captures report 96 dpi at 100% and 144 dpi at 150%. Install, the in-place update from test version 1.0.0 to 1.0.1 and uninstall pass, and WACK passes on the x64 test package.
- Published x64 exe, `ui-capture.yml` run [53053716303](https://github.com/RunLumi/windows-foundry/actions/runs/53053716303): the same five gates pass.
- On ARM64 the shared helper had to recover the foreground from the image's first-run window, `WWAHost` and the Search flyout before the gates passed.

The screenshots of these runs were not looked at; the result is the drives' own checks.

**Not verified:** Narrator; 200% scale; a standard user; a screen shorter than 1080 px; a physical ARM64 PC; the Store-signed package. The live Store version (1.0.0) predates the focus and window-size fixes; a new package needs the owner's authorization.

## The shell wait on the installed ARM64 package (2027-01-01)

**Reverted on 2027-01-01 by the owner's decision; the code is not kept.** The wait (added in 09cc098) ran the self-test of its rule (`Test-FoundryShellWaitSelfTest`) and then waited before the first mode of `themes.ps1` (`Wait-FoundryShellSettled` in `tools/uitest/FoundryUi.psm1`, GitHub Actions only). It sent no key and stopped no process. It ended once no shell surface (the first-run sign-in page, WWAHost, SearchHost, StartMenuExperienceHost or the runner's console) had held the foreground for 5 s in a row, or after 60 s. The recovery steps described above still ran after it.

**Measured** in [msix-package run 53074303618](https://github.com/RunLumi/windows-foundry/actions/runs/53074303618) (head 09cc098, with `text-background.ps1` as the only drive, the setup of the failed 2026-12-31 run):
- Installed ARM64 (`windows-11-arm`): the wait ended unsettled after 60.2 s, with WWAHost holding the foreground for the whole wait. The recovery then asked the first-run sign-in window to close, stopped WWAHost and sent Escape to the SearchHost flyout. The themes gates passed in all six modes, and install, update and uninstall passed.
- Installed x64 (`windows-2025`), same run: the wait settled after 5.1 s with nothing in front.
- The ARM64 text numbers are the same as the published exe's (run 52721244194): the labels and the title measure 16.29:1 (High Contrast Black), 10.43:1 (White), 12.95:1 (#1) and 21:1 (#2), with 0 elements below 4.5:1 (`drive/text-background.md` in the job's artifact).

**Result and decision.** On ARM64 the shell did not leave on its own within 60 s, so the wait does not replace the recovery. It would add up to 60 s to an ARM64 run whose shell is in front at the start, as in this run. The owner answered "revert the wait" (2027-01-01), so the wait was reverted. The recovery is what passes.

**Not verified:** whether WWAHost leaves after 60 s; an ARM64 run that starts with the shell quiet (the x64 run is the only quiet case seen); the keyboard-only drive, which does not use the wait.
