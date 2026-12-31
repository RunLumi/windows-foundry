# Path Lens

Status: released in the Microsoft Store 2026-12-24 (see the [tracker](../../docs/STORE_RELEASE_TRACKER.md)); not every release gate is met.

Inspect the raw Windows PATH, highlight duplicates/empty entries and copy a reviewed cleanup proposal without writing registry state.

## Acceptance
- Read current user and system PATH without expanding environment placeholders. Read only; do not require admin.
- Preserve order and first spelling, deduplicate literal case-insensitive entries (including slash normalization), retain quoted/variable entries if not safely comparable. No assumptions about existence of paths.
- Flag empty slots and generate a proposal; user explicitly copies proposal. Do not modify the current shell, registry or system environment.
- This prototype is diagnostic: other environment variables, editing, backup/restore and change broadcast are future work.
- Paid hypothesis: profiles and diff/history across projects, not basic safe editing or recovery.

## Release evidence
Pending Windows x64/ARM64 build and real UI, Narrator, DPI, AOT, icon, localization, installer, signing, updates and customer validation. Unit test source exists; execution must be verified in CI. No account, entitlement or public release, and no backend beyond anonymous usage statistics (on by default, off in Settings).

## Next competitive milestone (not implemented)
Baseline: PowerToys Environment Variables; Rapid Environment Editor.

Simulate effective PATH order by shell and scope, show competing executables and unresolved variables, compare actual shell resolution, preview reversible user-only fixes; preserve raw types and order.

Acceptance: 20 seeded resolution cases across supported shells: >=95% correct predicted first match; no secret env values logged; exact user registry value/type restoration after edit.

Free: Diagnosis, conflict explanation, backup, safe edit and undo. Pro hypothesis: Per-project environment profiles and reproducible snapshots.

Evidence: [portfolio strategy](../../docs/products/COMPETITIVE_STRATEGY.md). Current source remains a prototype; the above is not a completed feature list.

## V2 product target (supersedes previous generic differentiator; not implemented)

Explain and fix a concrete command-resolution problem, not just edit environment variables.

Choose observed shell context; read process/user/system PATH, PATHEXT and ordered executable candidates; support a user-pasted trusted Get-Command -All report for existing PowerShell sessions; distinguish predicted vs observed, identify stale process environment and propose reversible user-scope diff. Never execute candidate binaries or arbitrary user input.

Benchmark: 30 seeded cases across cmd/PowerShell: duplicates, stale session, aliases, app execution alias, quoted path, PATHEXT; >=95% correct supported first-match diagnosis or explicit unknown, no false confident result; compare PowerToys plus native commands.

Free diagnose, safe edit/undo and report; $14.99 project-specific reproducible environment snapshots.

Full research: [Command Doctor](../../docs/products/briefs/15-path-lens.md). No promotion of prototype status until real evidence.


## Additional functional slice
Added ordered bare-command candidates from observed process PATH/PATHEXT on fixed local drives, no execution. Not actual shell precedence or reversible edits. Windows/test/benchmark evidence remains pending.

## Command Doctor resolution slice (2026-12-15)

What it does: for a bare command name, predicts which file a NEW Command Prompt or Windows PowerShell 5.1 session runs, from the saved system and user PATH (system entries first, as Windows builds it), PATHEXT, the working folder and the shell's built-in names. Optional pasted `where.exe` or `Get-Command -All` output from the affected window is compared with that prediction. Verdicts: Resolves, ShadowedDuplicate, ShellBuiltinWins, AppExecutionAliasWins, StaleSession, NotFound and Unknown. Unknown is returned instead of a guess when an earlier PATH entry cannot be checked (unresolved variable, network path, relative entry without a folder), when an extension is not in PATHEXT, or when PowerShell built-ins cannot be listed. For each shadowed file, the report says what would make it win. It also says when a user-only change cannot work: system PATH entries always come first. It offers at most one reordered user Path (raw, unexpanded text, copy only, never applied). It never proposes promoting an app execution alias. Nothing is executed except one fixed, no-profile `powershell.exe` listing of aliases, functions and cmdlets; no user input is passed to it.

Resolution rules measured with fixture scripts on Windows 11 Pro 26200 (cmd.exe, Windows PowerShell 5.1); `ShellGroundTruthTests` re-verifies them on every run with real shells:
- cmd: current folder first unless `NoDefaultCurrentDirectoryInExePath` is set; then PATH order; PATHEXT order within a folder; quoted entries are searched; relative entries resolve against the current folder; `.ps1` is never run.
- PowerShell 5.1: aliases, functions and cmdlets win (`where` runs Where-Object); the current folder is never searched; within a folder `.ps1` comes before PATHEXT (also before `.exe`); folder order beats extension order; **quoted entries are ignored**.
- Incumbent baseline: `where.exe` returns nothing for a file in a quoted PATH entry that cmd.exe does run, so `where.exe` can disagree with cmd.

Evidence (2026-12-15, Windows 11 Pro 26200 x64, .NET 10.0.405):
- `foundry check path-lens`: 0 warnings, 27/27 tests.
- Real-shell ground truth: 19 shell runs over 8 scenarios. The predicted file equals the file cmd.exe or PowerShell 5.1 actually ran in every run, including not-found and alias cases.
- Seeded benchmark: 32 cases, 32 correct, 0 confident wrong (gate ≥95%, 0 confident wrong). Caveat: the cases were written together with the implementation, so they guard regressions but are not independent evidence.
- UI driven through UI Automation on this PC's real PATH: 0 unnamed controls. Results: `python` gives the user Python 3.12 shadowing the WindowsApps alias; `where` in PowerShell gives ShellBuiltinWins; `where` and `git` in cmd give Resolves; a pasted stale `node` path gives StaleSession. Diagnosis takes 5–34 ms.
- Negative result found by that real run and fixed: the first build offered a reordered PATH that would make the Store python stub win over the real Python. That is now a regression test.

Not done or not verified: PowerShell 7 (not installed here, so unmeasured and not offered), profile-defined aliases without a paste, applying or undoing PATH edits (copy-only for now), and comparative timing against PowerToys Environment Variables or `Get-Command` with real users. No superiority claim. Status remains prototype.
## Real-shell cases ported from the resolver branch (2026-12-19)

Ported from the unmerged `products/command-doctor-resolver` branch, onto this app's own resolver (`CommandResolution.Diagnose`); the branch's second resolver was not ported.

- **Fixtures:** `tests/PathLens.Tests/Fixtures/resolution-cases.json` (33 synthetic cases, 17 cmd and 16 Windows PowerShell 5.1) and the script that recorded them, `resolution-cases.ps1`. Paths are stored as `{R}`/`{WA}` tokens; no personal paths. The ground truth and the where.exe / Get-Command answers are **the branch's run of 2026-12-17** (Windows 10.0.26300, PowerShell 5.1.26100); the script was not re-run here.
- **Replay:** `RealShellCaseReplayTests` feeds each recorded case to `Diagnose` through an in-memory file probe, so it does not depend on the test machine's PATH.

| Resolver | Correct | Unknown | Confidently wrong |
|---|---|---|---|
| Main's resolver before this change | 28/33 | 1 | **4** (c08, p07, c12, p03) |
| After the fixes below | **32/33** | 1 (c09) | **0** |
| `where` (cmd) / `Get-Command` (PowerShell), recorded | 26/33 | – | 7 |

**Real bugs in main found by the cases, now fixed with tests:**
- An entry with spaces around it was trimmed and searched. Re-measured here with cmd stubs: cmd skips an entry with a leading or trailing space; PowerShell 5.1 skips a trailing space but searches an entry with only a leading space. The branch had assumed both skip both. `ShellGroundTruthTests.PathEntryWithSpacesFollowsEachShellsRule` checks all three paddings on both real shells.
- cmd internal commands (for example `ver`) were not modelled, so a `ver.exe` on PATH was predicted to run. Now ShellBuiltinWins; real-shell check added.
- PowerShell also finds a file named exactly as typed, after `.ps1` and PATHEXT, and opens it with its file association. A file without an extension in an earlier folder therefore wins. It is now a candidate, and the summary says "opens" instead of "runs". The real-shell test does not run this case, because it would open an app.
- **Pasted where.exe output gave a false StaleSession** when one folder held `tool.exe` and `tool.cmd`. Re-measured here: where.exe lists one folder's matches alphabetically (`.bat`, `.cmd`, `.exe`). It also searches the working folder when NoDefaultCurrentDirectoryInExePath is set, and it searches entries with a trailing space that cmd skips. The comparison now allows for all three. A where.exe "Could not find files" paste plus a match on a new session's PATH is reported as StaleSession. Only the English message is recognised.
- `PastedNativeOutputRaisesStaleSessionOnlyWhenTheTerminalReallyIsStale` pastes the recorded native answer for every case. Expected: StaleSession exactly for the 3 new-terminal cases where the old terminal disagrees (c15, c17, p13), and none elsewhere.

**Kept as is, on purpose:** an unexpanded `%VAR%` entry before the match stays **Unknown** (c09), although both shells skip it. Main's design prefers Unknown for an unresolved variable.

**Deliberately not ported:**
- The branch's `Resolution.cs`: a second resolver duplicating this one.
- `SessionReport` (one-line clipboard commands that capture a terminal's PATH and Get-Command list). It needs the branch's two-answer window, and that would replace this app's layout.
- The branch's `en-US/Resources.resw`: this window still uses inline strings, so moving to `.resw` is a separate localization change.
- The 88-case set from the older `products/command-doctor-resolution` branch: not ported.

Checks (2026-12-19, Windows 11 Pro x64, .NET 10): `foundry check path-lens` passed with 0 warnings and 35/35 tests (was 27). Real-shell ground truth: 26 runs (was 19), all matching. Seeded benchmark: 32/32. The `foundry validate`: 19 apps valid. win-x64 Native AOT publish: 0 warnings, launch check passed. **Not verified:** the new notes in the real window, ARM64, PowerShell 7, and non-English where.exe output. Status remains prototype, with no superiority claim.

## Finding which file a command runs: measured answers (2026-12-24)
Run with `tests/PathLens.Tests/Fixtures/measure-which-command.ps1.txt`, as administrator, on two GitHub-hosted machines: Windows 11 Enterprise 10.0.26200 (ARM64) and Windows Server 2025 10.0.26100 (x64), with cmd.exe, Windows PowerShell 5.1 and PowerShell 7.6.11. Both gave the same results ([run](https://github.com/streamentry/windows-foundry/actions/runs/51562795298); its logs expire, so the results are copied here).

| Case | cmd.exe runs | `where` lists first | PowerShell 5.1 and 7 run |
|---|---|---|---|
| Two PATH folders hold `tool.cmd` | First folder | First folder | First folder |
| The current folder also holds it | Current folder | Current folder | PATH copy |
| `mixed.cmd`, `mixed.exe`, `mixed.ps1` in one folder | `mixed.exe` | **`mixed.cmd`** | `mixed.ps1` |
| Quoted PATH entry | The file | **Nothing**, exit 1 | Not recognized |
| `dir.cmd` on PATH | Built-in `dir` | **`dir.cmd`** | Alias for `Get-ChildItem` (`Get-Command` only, not run) |

`Get-Command` agreed with what PowerShell ran in rows 1, 3 and 4; it was not asked in row 2.

- `where tool` in PowerShell prints nothing (`where` is an alias); `where.exe tool` works. `where /q` exits 0 when found and 1 when not.
- `curl` is an alias for `Invoke-WebRequest` in PowerShell 5.1 and `curl.exe` in 7. `where.exe curl` gives `curl.exe` in both.
- An environment block made for a new process has the system PATH first, then the user PATH. An already open process kept its old PATH; setting `$env:Path` from the saved machine and user values fixed it.
- The Python Store alias existed only on Server 2025 (0 bytes, reparse point). `where python` and `Get-Command python` both name it; `python --version` prints "Python was not found..." and exits 9009.

Not tested: a home PC, Windows Terminal, the Settings pages, a real Python beside the alias. PowerShell 7 was measured with the shell itself, not with this app, which does not support it.

The public guide `/windows/guides/which-command-windows/` uses these results (`site/src/data/guides.ts`). Update both together.

## When a command "is not recognized": measured answers (2026-12-24)
Run with `tests/PathLens.Tests/Fixtures/measure-not-recognized.ps1.txt`, as administrator, on the same two kinds of GitHub-hosted machine: Windows 11 Enterprise 10.0.26200 (ARM64) and Windows Server 2025 10.0.26100 (x64), with cmd.exe, Windows PowerShell 5.1 and PowerShell 7.6.11. Both gave the same results. The script in its present form is the [second run](https://github.com/streamentry/windows-foundry/actions/runs/51582902891); the [first run](https://github.com/streamentry/windows-foundry/actions/runs/51582285262) had no npx, `npm prefix`, `sysconfig` or PATH listing cases, and is the source of the two long search times. The logs expire, so the results are copied here.

Demand, read 2026-12-24: Stack Overflow questions with this error have 3.5M (pip), 2.5M (git), 1.5M (ng), 1.5M (javac) and 1.4M (adb) views; Google completes the sentence with "windows 11", "batch file", "cmd" and "python" (no volumes).

| PATH entry | cmd.exe | PowerShell 5.1 and 7 |
|---|---|---|
| The folder; also with a final backslash, or with a space inside its name | Runs | Runs |
| The program file instead of its folder | Not recognized | Not recognized |
| Space after the entry | Not recognized | Not recognized |
| Space before the entry | Not recognized | Runs |
| In quotation marks | Runs | Not recognized |
| No semicolon before the next entry | Not recognized | Not recognized |

- PowerShell 5.1 says "is not recognized as the name of a cmdlet, function, script file, or operable program"; PowerShell 7 says "as a name of a cmdlet, function, script file, or executable program".
- Exit codes for a missing name: `cmd /c` returns 1; `%errorlevel%` in a batch file is 9009.
- An unquoted path with a space fails with the part before the space as the name. In quotation marks it runs in cmd.exe; PowerShell prints the text unless `&` stands in front.
- cmd.exe does not find `script.ps1` as `script`; PowerShell does. Neither finds `shelltool.sh` as `shelltool`. cmd.exe runs a program in the current folder; PowerShell needs `.\`.
- Without System32 in PATH, `ping` and `where` are not recognized and `echo` works. In a batch file, `ping` is not recognized after `set path=C:\data`.
- A batch file saved as UTF-16 fails on its first line with unreadable characters. UTF-8 with a byte order mark works on these builds; older builds were not tested.
- The npm package `cowsay` in a project folder is not recognized there; `npx cowsay` runs it. `npm prefix -g` prints a folder; no global package was added to confirm it.
- With only Python's own folder in PATH, `pip` is not recognized; `python -m pip` works, and `sysconfig.get_path('scripts')` names the `Scripts` folder. `py -m pip` works too, but used Python 3.15 where `python` was 3.12 or 3.13.
- `where /r "%ProgramFiles%" git.exe` took 113 s (x64) and 173 s (ARM64); limited to `%ProgramFiles%\Git` it took 3 s on x64. It lists several copies.
- `setx PATH "%PATH%;<folder>"` with a PATH of 1,390 characters warned, saved 1,024 characters, dropped the existing user entry, did not add the folder and reported SUCCESS. With a short PATH it copied System32 into the user PATH.
- `[Environment]::SetEnvironmentVariable` on the user PATH replaced `%TEMP%` with its value and changed the registry type to plain text. The guide does not suggest it.

Not tested: a home PC, Windows Terminal, the Environment Variables window, react-scripts, ng, ts-node, and this app on these cases.

The public guide `/windows/guides/not-recognized-internal-external-command/` uses these results (`site/src/data/guides.ts`). Update both together.

## Keyboard-only core task (2026-12-28)

Drive: [keyboard-only.ps1](tests/ui/keyboard-only.ps1). It sends real key presses to the published exe and reads focus, names and the status line through UI Automation. It closes the window with the app's own close. It runs on GitHub's Windows runner: `gh workflow run ui-capture.yml -f slug=path-lens -f drive=apps/path-lens/tests/ui/keyboard-only.ps1`.

Results:
- Run [52264711501](https://github.com/RunLumi/windows-foundry/actions/runs/52264711501) on `2894a79` (before the fix): failed with one problem. Enter on Diagnose moved focus to the paste box (Observed). The app disabled the focused button while the diagnosis ran, and WinUI then moved focus to the next control.
- Run [52265444557](https://github.com/RunLumi/windows-foundry/actions/runs/52265444557) on `42e68ff`: passed, 0 problems, drive exit 0 in 13.6 s.
  - Launch focus is on Command, the first field. Before the fix no control had focus at launch.
  - The Tab order is a closed loop in both directions: Settings, Command, Shell, Working folder, Diagnose, Observed, Diagnosis, the PATH review header, and back to Settings.
  - Enter in Command diagnoses `cmd` ("Nothing was run and nothing was changed."); focus stays in Command.
  - Tab to Diagnose and Enter: focus stays on Diagnose.
  - Tab to Copy report and Enter: the status line says "Report copied."; focus stays on Copy report.
  - The PATH review header opens with Enter (the drive also tries Space). Refresh reports the user entries; Tab reaches the user PATH field.
  - Settings opens with Enter. In this build the usage switch is disabled, so focus goes to the privacy link; Escape returns focus to Settings.
  - Every interactive control and every focus stop is named (`accessibilityIssues` is empty). The launch capture (light theme) lists 0 unnamed controls.

Changes in `src/PathLens.App/MainWindow.xaml.cs`: Diagnose is no longer disabled during a run; a flag ignores a second request. Focus starts in Command on load and on activation, as in Document Change Evidence.

Not verified: Narrator reading order; 150% and 200% scale, high contrast and the dark theme in this drive; ARM64; choosing the shell with the keyboard (the drive stops on Shell and does not change it); the release build with its telemetry values (this build has none, so the usage switch is disabled and focus goes to the privacy link).

Findings for owner review, not changed in this run:
- The launch capture opens at 754 x 512 DIPs at 96 dpi. With the PATH review collapsed, every control is inside the window, but the Diagnosis box shows about 30 px. With the review expanded, this drive does not measure whether its fields are inside the window. The default size at 150% (ROADMAP, Platform) stays open.
- This drive does not check whether a focused control is on screen (UI Automation `IsOffscreen`).

## Default window size and DPI (2026-12-28)
ROADMAP (Platform) lists Command Doctor among the apps whose fields are cut off at the default window size, seen at 150%. Windows gives a new window the same physical size at every scale, so at 150% the same window has fewer DIPs for its content. On the runner's 1024 x 768 display at 100%, the launch window measured 754 x 512 DIPs at 96 dpi and its Diagnosis box showed about 30 px (the 2026-12-28 16:16 finding, estimated by eye; the gate below measures 56 DIPs for the same window).

`tests/ui/default-window.ps1` measures the default window with UI Automation geometry and the window's DWM frame, without resizing it or pressing keys. `tests/ui/dpi-scale-gates.ps1` runs it on the runner's 1024 x 768 display at 100%, then on a 1920 x 1080 display at 100% and at 150%, and runs the keyboard-only drive at 150%. A pass needs:
- Settings, the command box, Shell, Working folder, Diagnose, Copy report, the PATH review header and the status line fully inside the window (2 px tolerance);
- at least 100 DIPs of the Diagnosis box visible inside the window;
- the app reports 96 x scale / 100 dpi on its launch capture.

**The fix** (`MainWindow.xaml.cs`, `SizeToDefault`): the window opens at 960 x 660 DIPs, scaled to its DPI, clamped to the work area and centered. The approach is the one Document Change Evidence uses (2026-12-27). No XAML or string changed.

**Before the fix** (control runs [52304349759](https://github.com/RunLumi/windows-foundry/actions/runs/52304349759), head 47e348f, and [52303853677](https://github.com/RunLumi/windows-foundry/actions/runs/52303853677), head 2800a6c; app code as on origin/main 41ba06d; the control branch was deleted after its runs):
- 1024 x 768 at 100%: window 754 x 512 DIPs at 96 dpi; Diagnosis 56 DIPs visible; failed.
- 1920 x 1080 at 100%: window 1426 x 746 DIPs; Diagnosis 308 DIPs visible; passed.
- 1920 x 1080 at 150%: window 948 x 484 DIPs at 144 dpi; Diagnosis 46.7 DIPs visible; failed.
- Keyboard-only core task at 150%: passed.

**After the fix** (run [52304337794](https://github.com/RunLumi/windows-foundry/actions/runs/52304337794), head e226e1f, `dpi-scale-gates.ps1` on the published x64 exe; exit 0 in 22.9 s):
- 1024 x 768 at 100%: window 946 x 653 DIPs (the visible frame; the window is requested at 960 x 660), 96 dpi; Diagnosis 215.0 DIPs visible; passed.
- 1920 x 1080 at 100%: window 946 x 653 DIPs; Diagnosis 215.0 DIPs visible; passed.
- 1920 x 1080 at 150%: window 948 x 654 DIPs at 144 dpi; Diagnosis 216.7 DIPs visible; every checked control inside the window; passed.
- Keyboard-only core task at 150%, same run: passed with 0 problems; launch focus on Command; no control without an accessible name; the app closed itself.

An earlier run of this change, before the 1024 x 768 gate was added (run [52303253174](https://github.com/RunLumi/windows-foundry/actions/runs/52303253174), head ee24cb3), passed the two 1920 x 1080 gates.

**Not verified:** the PATH review expanded at the default size (measured 2026-12-29, see the section below); 200% scale (the runner's largest mode, 1920 x 1080, allows 175%); a screen smaller than 1024 x 768; Narrator; high contrast and the dark theme at the default size; ARM64; the installed MSIX package; a standard user; the release build with its telemetry values (this build has none, so its usage switch is disabled). The live Store version (1.0.0) does not include this change; a new package needs the owner's authorization.

## PATH review open at the default window size (2026-12-29)
The 2026-12-28 sections measured the window with the PATH review closed. This section measures it open, as a user sees it.

`tests/ui/default-window.ps1 -ExpandReview` opens the review through its own pattern (Expand), then checks the window twice: as the review opens (`expanded.png`) and after Refresh, which only reads PATH (`expanded-refreshed.png`). It checks that Settings, the command box, Shell, Working folder, Diagnose, Copy report, the review header and the status line are fully inside the window; that the review's Refresh, Copy user proposal, Summary, User PATH and System PATH are fully inside it; and that the Diagnosis box shows at least 100 DIPs. This section measured the window before the layout change below. The composite gate (`dpi-scale-gates.ps1`) runs the check now, at 100% on 1024 x 768 and at 100% and 150% on 1920 x 1080.

Measured on GitHub's Windows runner (`ui-capture.yml`, published x64 exe with no telemetry values; run [52347957299](https://github.com/RunLumi/windows-foundry/actions/runs/52347957299), head 55d80f2):
- Closed (unchanged): the Diagnosis box shows 215.0 DIP at 100% and 216.7 DIP at 150%.
- The window is 946 x 653 DIP at 96 dpi (1024 x 768 and 1920 x 1080 at 100%) and 948 x 654 DIP at 144 dpi (150%).
- As the review opens: the Diagnosis box has no bounds (UI Automation reports it offscreen), so 0 DIP are visible. The same result in all three modes. Every other checked control is inside the window: Refresh (428 to 461 DIP at 100% on 1024 x 768), Copy user proposal, Summary (469 to 488), User PATH (496 to 555), System PATH (563 to 622) and the status line (651 to 670, inside the 683 DIP bottom edge).
- After Refresh: the status line has no bounds (offscreen), so it is cut off. The Diagnosis box is still 0 DIP. System PATH ends at 682 DIP, inside within the 2 px tolerance.

So with the review open at the default size, the Diagnosis output disappears, and after Refresh the status line goes too. The review itself, its buttons and its two PATH boxes stay visible. This is the ROADMAP Platform item ("fields are cut off or hidden") for this state. The 2026-12-28 default-size fix does not cover it.

How the drive found the review (both failed runs are kept as history):
- Run [52346095222](https://github.com/RunLumi/windows-foundry/actions/runs/52346095222) failed in the expanded measurement with "Unsupported Pattern": the smallest element named "PATH review..." is the header's text block, which supports no pattern. Fixed in 111bc94: the header is the smallest element that supports Invoke, Toggle or ExpandCollapse.
- Run [52347020527](https://github.com/RunLumi/windows-foundry/actions/runs/52347020527) measured all three modes but reported "the review did not open". That was a false positive: the header box it compared with was the review's whole Expander box. In UI Automation the Expander is a Button with ExpandCollapse that spans the whole review; its header text is a separate Text element with no pattern. The check is removed in 55d80f2. The expanded state is now judged by the Expander state ("ExpandCollapse: Collapsed, then Expanded" in every mode) and by the boxes of the review's controls.
- Run [52347957299](https://github.com/RunLumi/windows-foundry/actions/runs/52347957299) is the measurement above. Each offscreen control is reported with its IsOffscreen flag, and every element named "PATH review..." is listed with its patterns and box.

Not verified: 200% scale and high contrast with the review open; Narrator; ARM64; the installed package; a screen shorter than the default window. The live Store version (1.0.0) predates the 2026-12-28 default-size change, so this state is measured on main only.

### Layout change: the form scrolls (2026-12-29)
The whole form is now in a vertical `ScrollViewer` (`src/PathLens.App/MainWindow.xaml`), and the Diagnosis box has a minimum height of 160 DIPs. This is the ROADMAP's "make the form scroll" option. The closed window does not change in practice: its content still fits, so the Diagnosis box keeps filling the window (215.0 DIP at 100% and 216.7 DIP at 150%, as before). With the review open, the page scrolls instead of cutting the output off.

`tests/ui/default-window.ps1 -ExpandReview` checks two positions. With the page at the top, as the review opens: Settings, the command box, Shell, Working folder, Diagnose, Copy report and the review's title are fully inside the window, and the Diagnosis box shows at least 100 DIPs. With the page scrolled to the bottom, as the review opens and after Refresh (which only reads PATH): the review's Refresh, Copy user proposal, Summary, User PATH and System PATH and the status line are fully inside the window. `tests/ui/dpi-scale-gates.ps1` runs these at 100% on 1024 x 768, and at 100% and 150% on 1920 x 1080, beside the closed-window gates and the keyboard-only drive at 150%.

Measured on GitHub's Windows runner (published x64 exe, no telemetry values):
- Layout head 8afa283, run [52350467019](https://github.com/RunLumi/windows-foundry/actions/runs/52350467019): the review-open checks pass in all three modes with 0 problems. With the page at the top the Diagnosis box shows 185.0 DIP at 100% and 184.7 DIP at 150%; it showed 0 DIP before the change. Bottom of the page at 100% on 1024 x 768: Refresh 416 to 449 DIP, Summary 457 to 476, User PATH 484 to 543, System PATH 551 to 610, status line 639 to 658 (window bottom edge 683). After Refresh the status line stays at 639 to 658 and System PATH ends at 610.
- Composite head 54e5e4a, run [52351356879](https://github.com/RunLumi/windows-foundry/actions/runs/52351356879): all six default-window gates pass (the closed window and the review open, at 100% on 1024 x 768, at 100% and at 150% on 1920 x 1080), and the keyboard-only drive at 150% passes with 0 problems. The run took 42 s.

Not verified: 200% scale, high contrast and the dark theme with the review open, Narrator, ARM64, the installed package, and a screen shorter than the default window. The keyboard drive opens the review and reaches its User PATH field at 150%; it does not check where focus is when the page scrolls.

## Dark and high contrast with the PATH review open (2026-12-29)
Drive: [default-window.ps1](tests/ui/default-window.ps1) with `-ExpandReview` and either `-AppTheme Dark` or `-HighContrast <scheme>`. The composite [dpi-scale-gates.ps1](tests/ui/dpi-scale-gates.ps1) runs them after its other gates: the dark theme and the four Windows high contrast schemes (High Contrast Black, High Contrast White, High Contrast #1 and #2) at 100% on 1024 x 768 and at 150% on 1920 x 1080. Every mode runs the layout checks of the light theme: the window and its controls, the Diagnosis box with at least 100 DIPs visible at the top, and the review's controls and the status line at the bottom, before and after Refresh.

Every saved image is also checked. The dark theme's median luminance must be below 0.25. In a high contrast scheme the window must be drawn only in system colours: no more than 0.5% of pixels off the scheme's palette, and no more than 0.5% in filled areas of another colour. The scheme must apply, which means its window and window text colours equal its theme file's. The setting is restored in a finally block. The drive refuses to change it outside GitHub Actions unless `-AllowSystemChanges` is given.

Results (GitHub's Windows runner, `ui-capture.yml`, run [52387561740](https://github.com/RunLumi/windows-foundry/actions/runs/52387561740), head 6ade311, published x64 exe with no telemetry values): all 17 gates of the composite passed with 0 problems.
- Dark theme at both scales: median luminance 0.051 in all four images.
- High contrast, all four schemes at both scales: each scheme applied (High Contrast Black by the clean method, the other three by the recorded name). Off-palette pixels 0.03% to 0.04%; pixels in filled off-palette areas 0.001% to 0.007%.
- The keyboard-only core task at 150% passed in the same run.

Controls (two test branches, both deleted after their runs):
- Control 1: a fixed gray background on the Diagnosis box (run [52388691270](https://github.com/RunLumi/windows-foundry/actions/runs/52388691270), head dde0fa8). The gray shows in the dark theme's image. In High Contrast Black Windows replaces it with the system colour, so the high contrast gates pass, as they should.
- Control 2: a fixed gray background on the root panel (run [52389838471](https://github.com/RunLumi/windows-foundry/actions/runs/52389838471), head d22e9df). The dark gates fail at both scales, with median luminance 0.502 and 0.518 against a limit of 0.25, so the dark check sees a real background change. The high contrast gates still pass, because Windows forces system colours over an explicit Background on these panels too.
So in high contrast the palette check cannot see an explicit XAML colour in this app. It would see drawing that Windows does not override, such as custom-drawn content. That case is not tested.

Finding for owner review (not changed): in the High Contrast Black screenshot the text labels sit on gray boxes: the title, the field labels and the Diagnosis label. The gate passes because the boxes use system colours, and it does not check which background a text sits on. Document Change Evidence has the same finding ([its PRODUCT.md](../local-ai-workbench/PRODUCT.md), 2026-12-28, finding 2), and the owner decision is the same: whether the boxes are wanted. A text-background check would catch them. Layout and colours change only after the owner decides.

Not verified: 200% scale (the runner's largest mode allows 175%); Narrator; ARM64; the installed package; a standard user; the release build with its telemetry values. The text behind the labels is measured in the next section. The live Store version (1.0.0) does not include this change, and a new package needs the owner's authorization.

## Text behind each label, high contrast schemes (2026-12-29)
Drive: [text-background.ps1](tests/ui/text-background.ps1), which runs [default-window.ps1](tests/ui/default-window.ps1) with `-ExpandReview -TextBackground` for the four Windows high contrast schemes at 1024 x 768 and 100%. The helper is `Get-FoundryTextBackground` in `tools/uitest/FoundryContrast.psm1`. For each element with text it records the element's box from UI Automation, the colour of that box's border (Surround), the smallest box around the pixels that differ from Surround (Ink: the text and any box behind it), the most common colour inside Ink (Background), the most common contrasting colour (Text), and the WCAG contrast ratio between them. The drive is report only: the layout and colour gates of `default-window.ps1` still decide pass or fail, and the helper's self-test on a synthetic image runs first.

Results (GitHub's Windows runner, `ui-capture.yml`, run [52426685212](https://github.com/RunLumi/windows-foundry/actions/runs/52426685212), head 42be22d, published x64 exe with no telemetry values). The self-test and the default-window gates passed in all four schemes. At the top of the review open state (10 of 11 elements measured):

| Scheme | Background behind the labels | Scheme's system Window colour | Lowest ratio (element) | Below 4.5:1 |
| --- | --- | --- | --- | ---: |
| High Contrast Black | #202020 | #202020 | 6.69 (Copy report, #A6A6A6) | 0 |
| High Contrast #1 | #2D3236 | #2D3236 | 5.32 (Copy report, #A6A6A6) | 0 |
| High Contrast White | #FFFAEF | #FFFAEF | 5.43 (Copy report, #676767) | 0 |
| High Contrast #2 | #000000 | #000000 | 8.63 (Copy report, #A6A6A6) | 0 |

The main labels measure 16.29:1 (white on #202020) in Black, 12.95:1 in #1, 10.43:1 (#3D3D3D on #FFFAEF) in White, and 21:1 in #2. The same holds with the review closed and scrolled to the bottom (`text-background.md` in the artifact has every element). The drive writes `text-background.json` and `text-background.md` into the run's `ui-capture-path-lens` artifact.

Finding for owner review (not changed): in High Contrast Black and #1 the labels sit on boxes filled with the scheme's system Window colour (#202020 and #2D3236), while the page around the title and the Diagnosis box is #000000 (their Surround and Outside colours). The boxes therefore read as boxes because the page does not use the system Window colour. Contrast is not the issue: the lowest label is 5.32:1. The owner decides whether the boxes are wanted, and whether the page should use the system Window colour instead. This is the same finding as Document Change Evidence (2026-12-28, finding 2), and layout or colours change only after that decision.

Limits, and what this does not show:
- The title's element border is #000000 in every scheme, including High Contrast White where the page is #FFFAEF, so its surround is not the page there. Read its row as indicative.
- The "User PATH" row has no measurable ink (it is 2 px tall where the scroll area clips it), so it is unmeasured.
- UI Automation's TextPattern returned no text lines on the runner (every element used its own box), so the ink inside each element's box stands in for tight text boxes.
- When glyphs cover half of the ink or more, the helper reads the text colour as the background. No label here reached that, and the self-test covers only the small-coverage case.
- Only 1024 x 768 at 100%, with the review closed, open at the top and open scrolled to the bottom. Not measured: 150% and 200% scale with this helper (200% cannot be set on the runner), the dark theme, Narrator, ARM64, the installed package, a standard user.
- The ratios are WCAG 2.x relative-luminance ratios of the colours read from the window image. This is a measurement, not a certified accessibility audit.

## Text behind each label, page regions checked (2026-12-30)
The shared helper gained a region rule (`Region`; see the local-ai-workbench section of 2026-12-30). Re-run on GitHub's Windows runner (`ui-capture.yml`, drive `apps/path-lens/tests/ui/text-background.ps1`, head b68aeba): run [52721258161](https://github.com/RunLumi/windows-foundry/actions/runs/52721258161) passed with exit 0. The self-test passed, and the default-window gates passed in all four high contrast schemes.

No element of Command Doctor's window has a region, so the labels are the same as in the 2026-12-29 section: the main labels measure 16.29:1 (High Contrast Black), 12.95:1 (#1), 10.43:1 (White) and 21:1 (#2). The lowest measured label per scheme is 6.69:1 (Black, "Copy report" in #A6A6A6), 5.43:1 (White, "Copy report" in #676767), 5.32:1 (#1, "Copy report" and "Copy user proposal" in #A6A6A6) and 8.63:1 (#2). The 2026-12-29 numbers stand.

Limits: as in the 2026-12-29 section. The "User PATH" row is still unmeasured, because its box is clipped by the scroll area.

## Text behind each label after the helper's region rule change (2026-12-31)
The shared helper's region rule changed in `tools/uitest/FoundryContrast.psm1` (PR 161: large text is no longer read as a region). Command Doctor's labels have no region, so the report should not change. Run [52939816099](https://github.com/RunLumi/windows-foundry/actions/runs/52939816099), `ui-capture.yml` with `drive=apps/path-lens/tests/ui/text-background.ps1`, on head 27055a1: conclusion success. Its `text-background.md` is identical, line for line, to run [52721258161](https://github.com/RunLumi/windows-foundry/actions/runs/52721258161) (84 lines, no differences). Report only; no app code changed.

## Keyboard drive: focus recovery and the installed package (2026-12-30)
Drive: [keyboard-only.ps1](tests/ui/keyboard-only.ps1). Change (test only; no app code, no package), following port-lens's drive (`apps/port-lens/PRODUCT.md`, "Installed package on ARM64: focus recovery", PR 154):

- `Reach-Stop` reads the focus before every press. When another process holds it, the drive records the step, the process and the control in `focusLeftApp`, calls `Restore-FoundryFocus` (`tools/uitest/FoundryUi.psm1`) with no key sent, and chooses its next key from the focus it reads. If the app cannot get focus back, the step fails and names the process. Every stop Tab passes over is logged, so a control without a name is reported even when it is not the target.
- Focus-loss drill: on GitHub Actions, or with `-FocusDrill`, the taskbar takes the foreground once before step 6 (`Invoke-FoundryFocusDrill`), with focus in the User PATH field where step 5 left it. The first step after the drill must record a focus loss, or the drive fails, so the recovery path runs in every CI run.
- `-AppUserModelId <PackageFamilyName>!App` runs the installed MSIX package, activated through the shell with its package identity. `tools/msix-smoke.ps1 -Drive` passes it. Without it the exe is started directly. Before this change the drive could not run on an installed package.

Runs (head `c012c04`, branch `idea-loop/2026-12-30-path-lens-focus-recovery`, PR 156):
- `msix-package.yml` [52758236549](https://github.com/RunLumi/windows-foundry/actions/runs/52758236549), test flavor, drive `apps/path-lens/tests/ui/keyboard-only.ps1`: success. The installed x64 package and the installed ARM64 package each ran the keyboard drive between the smoke test's first launch and its update: exit 0, 0 problems. Both architectures were installed, launched, updated to 1.0.1.0 and uninstalled (job `smoke-arm64` passed).
- `ui-capture.yml` [52758256519](https://github.com/RunLumi/windows-foundry/actions/runs/52758256519), published x64 exe, same drive: success, 0 problems, launch capture at 96 dpi.
- `ui-capture.yml` [52758948563](https://github.com/RunLumi/windows-foundry/actions/runs/52758948563), published x64 exe, drive `apps/path-lens/tests/ui/dpi-scale-gates.ps1`: success. The default-window gates pass at 100% and 150% with the PATH review open, in the dark theme and in the four high contrast schemes, and the keyboard drive at 150% passed on a 144 dpi launch capture.

In every keyboard run above the drill took focus (`explorer`, a taskbar pane), and the first step after it recorded that one focus loss, at "to Settings, press 0". No run recorded any other focus loss. So no natural focus race happened in these runs, and the race that port-lens saw on ARM64 (run 52657651925) was not reproduced on path-lens. The drill proves the recovery path, not the cause of that race.

Verification on this PC: `tools/foundry.py validate` passes (20 apps); `tools/tests` 49 OK; `foundry check path-lens`: 0 warnings, 0 errors, 35 of 35 tests pass; the script parses with 0 errors in Windows PowerShell 5.1, and it is ASCII with CRLF line endings. Foundry CI [52758315136](https://github.com/RunLumi/windows-foundry/actions/runs/52758315136) on the same head: `Foundry required` passed.

Store state: Command Doctor is Live since 2026-12-24 (Store ID `9N1WL71R54R6`, version 1.0.0). Its public page answered HTTP 200 after one redirect on 2026-12-30 (read only). No Store package was built and nothing was submitted. The live 1.0.0 package does not contain this drive change.

Not verified: a focus race on path-lens without the drill; Narrator; 200% scale; the Store-signed package. This is test evidence from GitHub's virtual machines, not from a physical PC or a signed build.
