# Port Lens

Status: released in the Microsoft Store 2026-12-24 (see the [tracker](../../docs/STORE_RELEASE_TRACKER.md)); not every release gate is met.

Display a snapshot of Windows TCP and UDP endpoints with PID and best-effort process name; filter by port, address or process.

## Acceptance
- Run Windows' built-in netstat.exe from SystemDirectory with fixed arguments -ano; no shell, elevation, packet capture, remote probes or process termination.
- Parse TCP, UDP, IPv4, IPv6 and localized state text; ignore headers/malformed lines. Display owning PID and best-effort process name (may exit or be inaccessible).
- Refresh explicitly with timeout; filter a captured snapshot. No background collection, export or admin privileges, and no network transmission beyond anonymous usage statistics (off in Settings).
- Paid hypothesis: history, differential snapshots and project filters; basic port ownership remains free.

## Release evidence
Pending Windows x64/ARM64 build and real UI, Narrator, DPI, AOT, icon, localization, installer, signing, updates and customer validation. Unit test source exists; execution must be verified in CI. No account, entitlement or public release, and no backend beyond anonymous usage statistics (on by default, off in Settings).

## Next competitive milestone (not implemented)
Baseline: Sysinternals TCPView; netstat; Resource Monitor.

On-demand diagnostic decision tree: bound listener, process identity, IPv4/IPv6 mismatch, excluded ranges where available, privilege/visibility uncertainty; copy redacted evidence and next safe steps; no automatic process kill.

Acceptance: 20 seeded bind/connect failure cases: >=90% correct cause or explicit unknown, zero destructive remediation; median diagnosis <=30s.

Free: Port diagnosis, endpoint snapshot and safe report. Pro hypothesis: Project watchlists and bounded history/diff.

Evidence: [portfolio strategy](../../docs/products/COMPETITIVE_STRATEGY.md). Current source remains a prototype; the above is not a completed feature list.

## V2 product target (supersedes previous generic differentiator; not implemented)

Explain why a specific local bind or connection failed, with evidence and uncertainty, rather than list sockets.

Select bind vs connect, protocol, address/family and port; correlate listeners, wildcard bindings and exclusions; distinguish observed conflict from hypothesis; show safe next checks for IPv6, containers/WSL and stale snapshots; export sanitized case report. Read-only by default, never terminate process, change exclusions/firewall or probe remote hosts.

Benchmark: 30 seeded Windows scenarios, including TCP/UDP, wildcard, IPv6, inaccessible PID, exclusion and no evidence; >=95% supported cases diagnosed correctly or unknown with reason, zero destructive actions and 30% faster median vs TCPView+netstat/netsh.

Free diagnosis and report; $14.99 repeatable project watchlists and bounded local history.

Full research: [Port Doctor](../../docs/products/briefs/20-port-lens.md). No promotion of prototype status until real evidence.


## Additional functional slice
Added TCP/UDP loopback/wildcard bind and TCP connect snapshot diagnosis with explicit evidence and unknowns. Not excluded-range inspection, active probes or WSL/firewall diagnosis. Windows/test/benchmark evidence remains pending.

## Port Doctor diagnosis slice (2026-12-15)
Implemented:
- Typed verdicts: InUse, Reserved, AddressMismatch, ListenerPresent, NoListener, NoConflictObserved and Unknown. Every Unknown states its reason; NoConflictObserved never claims availability.
- Excluded port ranges from read-only `netsh interface ipv4|ipv6 show excludedportrange protocol=tcp|udp`. Parsing ignores the localized header text. A bind inside a range is reported as Reserved with the 10013 (WSAEACCES) explanation (since 2026-12-24 only for ranges without an asterisk, see "Port error 10013"). TCPView and `netstat` do not show these ranges.
- Bind rules measured on real Windows sockets: an exact address match fails with 10048, while a specific address beside a wildcard depends on SO_EXCLUSIVEADDRUSE (10013 or success), so it is reported as Unknown with both outcomes explained. An IPv6-only `[::]` listener does not block or accept IPv4; netstat lists dual-mode sockets under both families.
- Connect diagnosis spots the `localhost`/IPv6 trap (for example a server on `[::1]` reached through `127.0.0.1`). Localized listener states are recognized through the language-independent foreign port `:0`. PID 4 points to HTTP.sys with `netsh http show servicestate`.
- Safe next checks only (no kill, firewall or reservation changes, nothing remote). The plain-text case report is copied only when you choose Copy report; Refresh has F5.

Evidence (Windows 11 Pro 26200 x64, .NET SDK 10.0.405):
- `foundry.py check port-lens`: 0 warnings, 34/34 tests.
- Seeded 30-scenario fixture from the V2 brief: 30/30, with 0 wrong observed verdicts and no destructive advice. Caveat: the same author wrote the fixture and the code.
- Negative result: the first rules expected InUse for specific-beside-wildcard binds and Unknown for `[::]`-only rows. Real-socket ground-truth tests (`RealSocketGroundTruthTests`) disproved both, and the rules and fixture were corrected to the measured Winsock outcomes. These tests open loopback sockets, run real netstat/netsh, diagnose, then perform the real bind or connect. The excluded-range 10013 test skips here because this PC has no ranges, so it needs a Hyper-V/WSL machine or CI.
- The real UI was driven through Windows UI Automation: Refresh (2.8 s) → Port → TCP connect → Diagnose produced AddressMismatch for a real `[::1]`-only listener, with owner name and Copy report enabled. Fixed a defect found there: the Refresh button had an empty accessible name.

Not yet measured: the brief's 30%-faster median versus TCPView+netstat/netsh needs timed trials with real developers; no user has tried it. Also pending: Narrator walkthrough, DPI, ARM64, WSL/container forwarding diagnosis and the installer. The status stays prototype.

## Measured real-socket regression set and connection-list comparison (2026-12-19)
Ported from the unmerged `products/port-doctor-verdicts` branch: its 80-case real-socket method, harness and raw results, plus its comparison with reading a connection list (TCPView or `netstat -ano`). Its second diagnosis engine and UI changes were not ported; main's verdicts and API stay as they are.

What was added:
- `tests/PortLens.Tests/Fixtures/measure-port-scenarios.cs.txt`: the harness, adapted to main's `PortDiagnosis.Analyze`. It records each scenario's netstat rows (holder PID written as 4242), the real default and exclusive bind or connect result, and main's verdict. One scenario was added: `0.0.0.0` + v6-only `[::]` as two separate sockets.
- `Fixtures/measured-2026-12-19.tsv`: re-measured on Windows 11 Pro x64, .NET SDK 10.0.405, with no excluded port ranges, 10 + 1 scenarios × 8 probes = **88 cases**. `Fixtures/measured-2026-12-15.tsv` is kept unchanged from the branch's earlier run (80 cases, made with a different engine; only its Winsock outcomes are used).
- `MeasuredScenarioTests`: 88 data-driven cases replay the recorded snapshot through main's `Analyze`. They assert the recorded verdict and that no definite verdict contradicts Winsock, check that all 80 outcomes of the earlier run reproduced, and fix the scores below. There are no live sockets, so the tests are deterministic on CI.

**Bug found in main and fixed.** One dual-mode `[::]` TCP listener appears as `0.0.0.0:P` and `[::]:P` rows of one PID. Main reported **InUse (10048)** for a new `0.0.0.0` or `[::]` bind beside it, but both binds really succeed (default and exclusive, on both runs): 2 wrong verdicts out of 88. Two separate wildcard sockets produce identical rows, and then the same binds fail with 10048 (the added scenario). That case is now **Unknown**, with both explanations. PID 4 (HTTP.sys) is outside the measurement and keeps InUse. UDP dual-mode was not measured, so this change applies to TCP only.

| Real-socket cases, main after the fix | Correct definite verdict | Unknown, other outcome measured | Unknown, not needed here | Wrong |
|---|---|---|---|---|
| All 88 cases (2026-12-19) | 68 | 11 | 9 | **0** |
| The branch's 80 cases | 64 | 9 | 7 | **0** |

"Not needed here" means this data set never showed another outcome. Examples: a specific bind under a non-exclusive wildcard holder, or `[::]` beside an IPv4 holder, which fails only if the new server enables dual-mode (not probed). They are hedges by design, not errors. The branch's own engine reported 67 correct and 13 unknown on its 80 cases. It answered several of these hedges definitively, but it also called a bind under a dual-stack listener "depends", so the counts are not directly comparable.

**Against reading a connection list (TCPView / `netstat -ano`).** The model is the usual reading: if the port is listed for the protocol, a bind fails and a connect works; otherwise the reverse. Scored on the same measured outcomes:

| | Right | Right for one socket option only | **Wrong** |
|---|---|---|---|
| List reading, branch's 80 cases | 53 | 5 | **22** (matches the branch's 53/5/22) |
| List reading, all 88 cases | 59 | 5 | **24** |
| Port Doctor (main), all 88 | 68 definite | 20 Unknown with reason | **0** |

Of the 24 cases list reading gets wrong, Port Doctor answers 12 definitively and correctly and marks 12 Unknown. Most of them are address-family cases: an IPv4 listener does not block an IPv6 bind, and `::1` is refused when only `127.0.0.1` listens.

**Not verified.**
- TCPView itself was not installed or launched. The list-reading model assumes it shows the same rows as netstat.
- No live excluded-range case: this PC has none, and creating one needs administrator rights.
- No timed tasks with people.
- No dual-mode probe socket or UDP dual-mode holder.
- WSL/container forwarding is still an open item.
- Single PC and single Windows build. The fixture author also wrote the scoring rules.

## Port error 10013: measured causes (2026-12-24)
Run with `tests/PortLens.Tests/Fixtures/measure-port-10013.ps1.txt`, as administrator, on two GitHub-hosted machines: Windows 11 Enterprise 10.0.26200 (ARM64) and Windows Server 2025 10.0.26100 (x64). Both gave the same results ([run](https://github.com/streamentry/windows-foundry/actions/runs/51542829362); its logs expire, so the results are copied here).

| Case (TCP, IPv4) | Bind or connect result | In `netstat -ano` |
|---|---|---|
| Port in a range reserved by a program (`CreatePersistentTcpPortReservation`, no asterisk in netsh) | 10013; Node.js `EACCES: permission denied`; Python `WinError 10013` | No |
| Port in an administered exclusion (asterisk in netsh) | **Opens normally** (.NET default and exclusive, Node.js, Python) | No |
| Same address and port already bound, exclusive or not | 10048 | Yes |
| `127.0.0.1` beside an exclusive `0.0.0.0` listener | 10013 | Yes |
| `0.0.0.0` beside an HTTP.sys listener | 10013 | Yes, PID 4 |
| Outgoing connection blocked by a Windows Firewall rule | 10013 on connect | Not checked |

- `net stop winnat` and `net start winnat` released both 100-port dynamic ranges on each machine.
- Adding an administered exclusion inside a range that is already reserved fails with "The process cannot access the file because it is being used by another process."
- `netsh interface ipv4 set dynamicport tcp start=49152 num=16384` is accepted.

**Two defects this shows in 1.0.0, fixed in source on 2026-12-24 but not in a released version (1.0.1 is prepared, not submitted):**
1. A port in an administered exclusion is reported as Reserved with 10013, but the bind succeeds. Scenario 8 of the seeded fixture expected the wrong verdict. Now only ranges without an asterisk give Reserved; an administered one is a note under Limits and the other checks decide.
2. For PID 4 (HTTP.sys) the summary predicts 10048; the measured error is 10013. The verdict InUse was right and stays; the text now names 10013 for TCP. UDP rows of PID 4 are not measured and keep the old text.

Checked in the running app on 2026-12-25 with `tests/ui/verdicts.ps1`: the installed 1.0.1 test package (x64, Windows Server 2025) gave the verdict that a real bind confirmed for an administered exclusion, an HTTP.sys port, an ordinary listener and a free port ([run](https://github.com/streamentry/windows-foundry/actions/runs/51726306806)). ARM64 is built, not run.

Not tested: Docker Desktop, WSL, UDP, IPv6, a home PC, and whether an exclusion or the dynamic range survives a restart.

The public guide `/windows/guides/socket-access-forbidden-10013/` uses these results (`site/src/data/guides.ts`). Update both together. Its note about the two mistakes in 1.0.0 stays until a fixed version is live in the Microsoft Store.

## Finding and stopping the program on a port: measured (2026-12-25)
Run with `tests/PortLens.Tests/Fixtures/measure-kill-port.ps1.txt`, as administrator, on two GitHub-hosted machines: Windows 11 (ARM64) and Windows Server 2025 (x64). Find commands ran in Command Prompt and both PowerShells (5.1 and 7), `taskkill` with every option in Command Prompt, and the Git Bash rows in Git Bash. Both gave the same results ([run](https://github.com/streamentry/windows-foundry/actions/runs/51634475809); its logs expire, so the results are copied here). The servers were small Node.js programs.

| Case | Result |
|---|---|
| `netstat -ano \| findstr :3830` with a server on 3830, a client of it and a server on 38301 | Lists all three; `findstr ":3830 "` too, because a space separates search words |
| The same with `findstr LISTENING \| findstr /c:":3830 "` | Lists only the server, in cmd and both PowerShells |
| `for /f "tokens=5" %a in ('netstat -aon ^\| findstr :3830') do taskkill /f /pid %a` | **Stops the server, its client and the server on 38301** |
| `taskkill /pid N` on a server that shares a terminal | Refused: "This process can only be terminated forcefully (with /F option)"; `/f` works |
| `taskkill /pid N` on a server with its own (hidden) console window | Works without `/f` |
| New bind right after the server was stopped, also with a TIME_WAIT row | Opens |
| `Get-NetTCPConnection -LocalPort N` after the server closed a connection | Also returns PID 0; `Stop-Process` then reports "Cannot stop process "Idle (0)"" but stops the server. With `-State Listen` there is no error |
| One Node.js server on `::` | Two rows in netstat, one in `Get-NetTCPConnection` |
| Two programs on one port, `127.0.0.1` and `::1` | The PowerShell one-liner stops both |
| Server restarted by a watcher script | Stopping the server: back within 2 seconds with a new PID. `taskkill /pid <watcher> /t /f`: both gone |
| Git Bash: `taskkill /pid N /f` | "Invalid argument/option - 'C:/Program Files/Git/pid'"; `//pid N //f` and `tasklist //fi "PID eq N"` work. `kill -9 N`: "No such process" |
| PID 4 (HTTP.sys) | `taskkill /f` as administrator: "Access is denied" |
| Standard user, own program | Found and stopped |
| Standard user, program of another user | PID and name are shown; `taskkill /f` and `Stop-Process -Force`: "Access is denied"; `netstat -b` needs elevation |
| UDP | No LISTENING row; `netstat -ano -p udp` shows the PID |

Demand, read on 2026-12-24 and 2026-12-25: two Stack Overflow questions with 6.4M (48198) and 4.1M (39632667) views; Google completes "kill process on port windows" in ten ways, among them powershell, cmd, windows 11 and git bash (no volumes).

Not tested: Docker Desktop, WSL, a home PC, Windows in another language, nodemon, pm2 and similar tools.

The public guide `/windows/guides/find-kill-process-using-port/` uses these results (`site/src/data/guides.ts`). Update both together.

## Keyboard-only core task (2026-12-29)
Drive: `tests/ui/keyboard-only.ps1` (test only; release checklist accessibility gate: keyboard and accessible names). It presses real keys in the published exe and checks, in order:
- launch focus is on Refresh, the first action;
- before a snapshot, Tab runs a closed loop of seven stops (Settings, Filter, Refresh, Problem type, Address, Port, Diagnostic evidence) and Shift+Tab runs it back;
- Enter on Refresh reads the snapshot, focus stays on Refresh and Diagnose becomes enabled;
- Problem type is set to TCP connect with Down and Enter, Port is replaced by typing 3901, and Diagnose (Tab, Enter) gives a report whose request reads "TCP connect 127.0.0.1 port 3901" and a verdict, with focus on Diagnose;
- Copy report, the filter (typing PID; the status line counts the endpoints shown), a second Enter on Refresh, and the Settings flyout (Escape returns focus to Settings);
- every control and every focus stop the drive passes over has an accessible name, and the endpoint list is named "Endpoints".

Defects found by the first drive run on the pre-fix build, fixed in `MainWindow.xaml.cs` and `MainWindow.xaml`:
1. No control had focus at launch, so keyboard users started on the unnamed window. Refresh now takes focus at launch and on activation, as Command Doctor does for its first field.
2. Refresh was disabled while it ran. A disabled button that has focus loses it, so Enter on Refresh moved focus to the next control (the same finding as Command Doctor's Diagnose button, 2026-12-28). Refresh stays enabled, and a guard ignores a second request until the first one finishes.
3. The endpoint list and the evidence box had no accessible name. They are named "Endpoints" and "Diagnostic evidence".

Runs (GitHub's Windows runner, `ui-capture.yml`, published x64 exe, 96 dpi):
- Pre-fix build (origin/main 3076cd5) with the same drive; its control branch was deleted after the runs. [52456175104](https://github.com/RunLumi/windows-foundry/actions/runs/52456175104) fails three checks: launch focus is on the window, focus is on Problem type after Enter on Refresh, and again after the second Enter on Refresh. [52456638791](https://github.com/RunLumi/windows-foundry/actions/runs/52456638791), with the endpoint list check added, also fails that the list has no accessible name.
- Fixed build, final drive: [52456628909](https://github.com/RunLumi/windows-foundry/actions/runs/52456628909) passes with 0 problems. Launch focus is on Refresh, the endpoint list is named "Endpoints", 0 controls lack a name, the report requests "TCP connect 127.0.0.1 port 3901", the status line gives "Verdict: NoListener.", and the filter counts 105 of 105 endpoints on the runner. [52456142019](https://github.com/RunLumi/windows-foundry/actions/runs/52456142019) passed the same checks before the list-name check was added.
- The first run on the fixed build, [52455469146](https://github.com/RunLumi/windows-foundry/actions/runs/52455469146), failed only on the tab-order expectation: the empty endpoint list is not a Tab stop, so the loop before a snapshot has seven stops, not eight. The drive was corrected; the app was not changed for it.

Findings for owner review (not changed; from the runs and the code):
- After a snapshot the endpoint list is one Tab stop. Its first row takes focus, and the row's name is its full text (protocol, addresses, state, PID and process), which a screen reader reads in full. Not measured with Narrator.
- Diagnose and Copy report are disabled while a refresh runs. If the user presses F5 (the Refresh accelerator) while Diagnose has focus, focus leaves Diagnose. The drive never does this.
- Typing in the filter before the first snapshot replaces the launch status "Refresh to view local endpoints." with "0 of 0 endpoints ..." (from `FilterChanged` and `ApplyFilter` in the code; not run).

Not verified: 150% and 200% scale (this drive runs at the runner's 96 dpi), high contrast and the dark theme, Narrator, ARM64, the installed MSIX package, and the usage switch in the flyout (this build has no telemetry values, so the drive reached the privacy link). The live 1.0.0 package and the prepared 1.0.1 (not submitted) do not contain these changes; a new package needs the owner's authorization.

## Keyboard-only core task at 100% and 150% scale (2026-12-29)
This supersedes the 150% item in the section above. `tests/ui/keyboard-only.ps1` takes `-ScalePercent` (100 to 300). At another scale it sets the display scale for the run, checks that the launch capture is drawn at 96 x scale / 100 dpi, and restores the scale afterwards. `tests/ui/dpi-scale-gates.ps1` (new) runs the drive at 100% and at 150% on a 1920 x 1080 display, as Command Doctor's gates do. The change is test-only; no app code changed.

Run [52489401545](https://github.com/RunLumi/windows-foundry/actions/runs/52489401545) (`ui-capture.yml`, branch head fa67561, GitHub's Windows runner, published x64 exe): the composite passes, exits 0 in 28.3 s, and reports 0 controls without an accessible name.
- 100% on 1920 x 1080: 96 dpi on the launch capture, 0 problems. Launch focus is on Refresh, the report requests "TCP connect 127.0.0.1 port 3901", and the filter shows 122 of 122 endpoints.
- 150% on 1920 x 1080: 144 dpi on the launch capture, 0 problems. Launch focus is on Refresh, the report requests the same, and the filter shows 121 of 121 endpoints.

The endpoint count differs by one between the two gates because each gate reads a live snapshot; the count is not a pass criterion.

Not verified: 200% scale (the runner cannot set it), Narrator, the dark theme and high contrast with this drive, ARM64, and the installed MSIX package. The live 1.0.0 package and the prepared 1.0.1 (not submitted) do not contain the 2026-12-29 focus fixes; a new package needs the owner's authorization. The test scripts do not change what ships.

## Dark theme and high contrast for the core task (2026-12-30)
`tests/ui/theme-gates.ps1` (new, test only) runs the keyboard-only core task (`keyboard-only.ps1`) in the dark app theme and in Windows' four high contrast schemes, at 100% on a 1920 x 1080 display and on the runner's 1024 x 768 display: ten gates. Before each gate the theme or scheme is set and checked. A scheme must apply (its window and window text colours equal its theme file's), and each dark gate records the `AppsUseLightTheme` value before and after its run. After each gate the setting that was found is restored. Each gate checks the two images the drive saves, `launch.png` and `after-diagnose.png`. In a high contrast scheme every pixel must be a system colour or a blend of two, and no filled area (a 3 x 3 block of one colour) may be in another colour (`Test-FoundryPalette`; at most 0.5% of pixels may fail either test). In the dark theme the median luminance must be below 0.25. The keyboard checks (focus, the report, accessible names and the app's own close) run in every gate, as they do at 100% and 150%. The checks are in the shared `tools/uitest/FoundryContrast.psm1`, which Command Doctor's gates use; file-organizer's `themes.ps1` runs the same rules from its own copy of the helpers. Their failure paths were shown by control runs in those apps: file-organizer, 2026-12-21, run [50708611166](https://github.com/RunLumi/windows-foundry/actions/runs/50708611166); Command Doctor, 2026-12-29, runs [52388691270](https://github.com/RunLumi/windows-foundry/actions/runs/52388691270) and [52389838471](https://github.com/RunLumi/windows-foundry/actions/runs/52389838471).

Runs (`ui-capture.yml`, published x64 exe, GitHub's Windows runner):
- [52573140357](https://github.com/RunLumi/windows-foundry/actions/runs/52573140357), first version of the drive (branch head b12b64c): nine gates pass. The dark gate at 1024 x 768 fails: both of its images are light (median luminance 1.0). That gate ran after four high contrast gates, and the dark gate at 1920 x 1080, which ran first, passed. The first version did not record the registry value, so the cause is not known.
- The drive now runs the dark gates first, waits 3 seconds after the theme is set and 5 seconds after a scheme is restored, and records `AppsUseLightTheme`. [52574592873](https://github.com/RunLumi/windows-foundry/actions/runs/52574592873) (head 0a5cc22): all ten gates pass. Both dark gates recorded 0 (dark) before and after their runs, and both images have median luminance 0.0.
- [52575970742](https://github.com/RunLumi/windows-foundry/actions/runs/52575970742) (head 0a5cc22): all ten gates pass again.

What the passing runs measured: each high contrast scheme applied at both sizes. High Contrast Black: window #202020 and window text #FFFFFF. High Contrast White: #FFFAEF and #3D3D3D. High Contrast #1: #2D3236 and #FFFFFF. High Contrast #2: #000000 and #FFFFFF. The off-palette share was 0.002% at most (High Contrast #2 at 1024 x 768), and no filled area was off-palette. The cause of the one failed gate is not established, and two passing runs on the final head do not prove it cannot recur. This drive found no new defect.

Not verified: the colour behind each label (report only; Command Doctor and Document Change Evidence have that measurement, and the owner decides whether the boxes behind labels are wanted; it is not run for Port Doctor), Narrator, 200% scale (the runner cannot set it), ARM64, the installed MSIX package and the signed package. The live 1.0.0 package and the prepared 1.0.1 (not submitted) do not contain this test. The test changes nothing that ships, and a new package needs the owner's authorization.

## Installed package: dark theme and high contrast (2026-12-30)
`tests/ui/theme-gates.ps1` and `tests/ui/keyboard-only.ps1` take `-AppUserModelId` (new; test only). With it, the drive runs the app of the installed MSIX package, activated through the shell with its package identity, as file-organizer's installed-package drives do. `tools/msix-smoke.ps1 -Drive` passes the argument, and `msix-package.yml` runs the drive on the installed test package between the smoke test's first launch and its in-place update. Without the argument the drives start the published exe, as before. The ten gates are the ones in the section above: the dark theme and the four high contrast schemes, at 100% on 1920 x 1080 and 1024 x 768.

Runs:
- x64, installed (`msix-package.yml`, test flavor, version 1.0.0): [52615574257](https://github.com/RunLumi/windows-foundry/actions/runs/52615574257) at 862de55, [52618356557](https://github.com/RunLumi/windows-foundry/actions/runs/52618356557) at de8e0c6 and [52620833772](https://github.com/RunLumi/windows-foundry/actions/runs/52620833772) at d48bb81. The x64 job passed in all three, and each smoke test step passed: signatures, install, launch, responsive after 2 s, the drive, the update from 1.0.0.0 to 1.0.1.0, relaunch and uninstall. In run 52615574257 all ten gates in `drive/theme-gates.json` are `passed`; the exe is the installed one under `C:\Program Files\WindowsApps\WindowsFoundry.LocalTest.PortLens_1.0.0.0_x64__kg29vda0cvs3c`, and `appUserModelId` is `WindowsFoundry.LocalTest.PortLens_kg29vda0cvs3c!App`.
- Published exe (`ui-capture.yml`, the same drive without the argument): [52615579796](https://github.com/RunLumi/windows-foundry/actions/runs/52615579796) at 862de55, [52618363257](https://github.com/RunLumi/windows-foundry/actions/runs/52618363257) at de8e0c6 and [52620839384](https://github.com/RunLumi/windows-foundry/actions/runs/52620839384) at d48bb81. All three passed; the drive exits non-zero when a gate fails. Run 52615579796 has all ten gates `passed` with `appUserModelId` empty.
- ARM64, installed. The `smoke-arm64` job of the same workflow has run the drive input since commit cb52b51 (2026-12-25). Runs 52615574257, 52618356557 and 52620833772 fail there. Install, launch and the 2 s check pass on `windows-11-arm`. Then every gate's keyboard-only run is refused at the foreground check: "The app window is not in the foreground; refusing to send keys to another program (foreground: 'WWAHost' pid 7876, main window title ''; app pid ...)". Windows keeps the foreground on that `WWAHost` window (the Web Account Manager host, a Windows process) through all ten gates. The caption click tried in de8e0c6 did not move focus, so it was reverted in d48bb81; the failure message now names the foreground window. What the window shows, and why it appears, is not established.

Why it matters: until the 2026-12-30 handling below, a keyboard drive could not run on `windows-11-arm` as the workflow was set up. The earlier ARM64 drives in that workflow (file-organizer's `outbound-traffic.ps1` in runs 51820467471 and 51927162003, 2026-12-26) pass, but they press no key and make no foreground check (`outbound-traffic.ps1` calls neither `Send-FoundryKey` nor `Assert-FoundryForeground`). A Store test run whose drive list includes a keyboard drive therefore fails its ARM64 job. Other apps are not checked yet.

Not verified: Narrator, 200% scale, the colour behind each label (report only), the light theme with the installed package (the drive covers dark and high contrast only), keyboard use of the ARM64 installed package, and the Store-signed package. The live 1.0.0 package and the prepared 1.0.1 (not submitted) do not contain this test. A new package needs the owner's authorization.
## Installed package on ARM64: keyboard drive (2026-12-30, PR 153)
The shared drive helper (`tools/uitest/FoundryUi.psm1`) changed. When the app's window is not in front, a drive now tries, in order: activation, as before; on GitHub Actions, closing a first-run sign-in page (top-level class `Shell_OOBEProxy`, titled "Microsoft account") with WM_CLOSE and stopping a `WWAHost` process that keeps the foreground; and a click on the app's own caption, sent only when the window under that point is the app's top-level window. Each step is followed by a check. The failure message names the window in front and the actions tried. No key goes to a window that is not verified in front.

Runs (`msix-package.yml`, test flavor, installed package):
- [52653466175](https://github.com/RunLumi/windows-foundry/actions/runs/52653466175), activation and diagnostics only: x64 passed; ARM64 keyboard-only refused. The foreground was a `WWAHost` window (pid 8492), and the window list showed the first-run sign-in page.
- [52654505667](https://github.com/RunLumi/windows-foundry/actions/runs/52654505667), sign-in page closed: the page closed, but the foreground stayed with another `WWAHost` window (pid 8604) that had no top-level window to close. Refused again.
- [52656137658](https://github.com/RunLumi/windows-foundry/actions/runs/52656137658), `WWAHost` process stopped: the foreground went to a Windows Search window (`SearchHost`, class `Windows.UI.Core.CoreWindow`, title "Search"). Refused again.
- [52657651925](https://github.com/RunLumi/windows-foundry/actions/runs/52657651925), caption click (final head): the ARM64 keyboard-only drive passed (exit 0). The theme gates on the same package passed nine of ten: dark at 1024 x 768 and the four high contrast schemes at 1920 x 1080 and at 1024 x 768. Dark at 1920 x 1080 failed at keyboard-only step 8 with "Tab did not reach Refresh within 3 presses; focus is on 'Address'". Its trace shows focus outside the app (a Pane, `inApp` false) between two Tabs, so the focus left the app for a moment during that step.
- x64 installed passed in all four runs; on the final head both drives passed on x64.

Not established: what takes the focus during the drive. The first-run sign-in page, the `WWAHost` process and the Search window appear on the runner image; why, and whether a runner setting removes them, is not known.

Status: the ARM64 keyboard drive is no longer refused by the runner. The ARM64 theme gates are not green: one gate lost focus once, in one run. A Store test run that includes `theme-gates.ps1` therefore fails its ARM64 job until that race is handled. The live 1.0.0 package and the prepared 1.0.1 do not contain these changes; a new package needs the owner's authorization.

Next: log the window in front after each key in the drive's trace, rerun `theme-gates.ps1` on the installed ARM64 package, and fix the step if the race recurs.

Not verified: a full pass of the ten ARM64 gates in one run; Narrator; 200% scale; the light theme with the installed package; the Store-signed package.

## Installed package on ARM64: focus recovery (2026-12-30, PR 154)
The race in the section above (run 52657651925): on the ARM64 installed package the dark gate at 1920 x 1080 failed at keyboard-only step 8, "to Refresh again". Its trace shows that after the Filter box held the typed `PID`, one Tab left the app: a Pane with no name, in another process (`inApp` false). The drive then sent its next Tab from the press count. The stops after it were Problem type and then Address, so focus must have come back to the app on Refresh (an inference from the stops), and Refresh was never reached. The process that held focus was not recorded, so it is not established.

Change (drive and shared test helper; no app code, no package):
- `Reach-Stop` in `keyboard-only.ps1` reads the focus before every press. When another process holds it, the drive records the event (step, process, control type and name) in `focusLeftApp`, then calls `Restore-FoundryFocus` (`tools/uitest/FoundryUi.psm1`, new, additive). It brings the app back without sending a key and reads the focus again; the next key is chosen from that focus. If the app cannot get focus back, the step fails and names the process.
- Focus-loss drill: on GitHub Actions, or with `-FocusDrill`, the drive makes the taskbar the foreground window once, with focus in the Filter box, before step 8 (`Invoke-FoundryFocusDrill`). The drill fails the drive when the taskbar does not take focus, so the recovery path runs in every CI run.
- `Get-FoundryFocus` also returns the owning process name.

Runs (`msix-package.yml`, test flavor, branch `idea-loop/2026-12-30-arm64-focus-race`, head 3c1868f, drive `theme-gates.ps1`): [52685822186](https://github.com/RunLumi/windows-foundry/actions/runs/52685822186). The package jobs and `smoke-arm64` passed (install, launch, update, uninstall). The x64 installed gates passed 10 of 10, and the ARM64 installed gates passed 10 of 10; each gate runs the keyboard-only core task. The drill took focus in all 20 keyboard runs (`explorer`: the Start button or a taskbar pane), and each time the drive brought the app back and reached Refresh. No other focus loss happened in those runs.

Not established: which process takes focus in the race, and whether it recurs without the drill. A recurrence now appears in `focusLeftApp` with its process. path-lens's keyboard drive has its own copy of the old Tab loop; it is unchanged in this run.

Not verified: Narrator; 200% scale; the light theme on the installed package; the Store-signed package. This is test evidence from the test package, not from a signed or Store build.

## Text behind each label in the high contrast schemes (2026-12-31)
Drive: `apps/port-lens/tests/ui/text-background.ps1` (test only; no app code changed). It is report only, like path-lens's `text-background.ps1`, and it uses the shared helper `Get-FoundryTextBackground` (`tools/uitest/FoundryContrast.psm1`). The helper's self-test runs first and must give 3.95:1 on the box, 21:1 on the page, a black region that is not measured, and 21:1 for a title of white rings (measured, not a region).

Gates: each of Windows' four high contrast schemes, at 100% on 1024 x 768 and at 150% on 1920 x 1080, with the window maximized. Three states per gate: launch (the endpoint list empty), after Refresh (the endpoint list read) and after Diagnose (the verdict and the report). The drive presses the buttons through UI Automation's invoke pattern, not with keys; the keyboard gates (`theme-gates.ps1`, `dpi-scale-gates.ps1`) cover the keys.

Run: [52800720863](https://github.com/RunLumi/windows-foundry/actions/runs/52800720863), `ui-capture.yml` with the drive input, on head c405a3a. The capture publishes the current main code as 0.0.1, so this is not the live 1.0.0 package. Conclusion success; the drive exited 0 in 135.2 s and all eight gates passed. Local, this PC: `foundry check port-lens` 0 warnings, 0 errors, 135 of 135 tests pass.

Result (report only):
- 256 element-states were read in the eight gates: 253 measured and 3 not measured (see below). Every measured label is at least 5.27:1 against the colour behind it, and none is below 4.5:1. The lowest is High Contrast White at 100%, "Loopback or wildcard address" (5.27:1). Lowest per scheme: High Contrast Black 6.69:1; High Contrast White 5.27:1 at 100% and 5.43:1 at 150%; High Contrast #1 5.32:1; High Contrast #2 8.63:1.
- Boxes: in High Contrast Black, White and #1 the labels sit on a box in the scheme's colour (#202020, #FFFAEF and #2D3236) over a black page, drawn tight around the text (`hc-white-1024x768-100/launch.png` in the run's artifact `ui-capture-port-lens` shows it). In High Contrast #2 the labels sit on the black page with no box. Whether the box is wanted is the owner's decision; the same decision covers Document Change Evidence and Command Doctor.
- Not measured at the time of this run (fixed the same day; see the section after this one): the title "Port Doctor" in High Contrast #2 at 150%, in all three states. The helper reads its white glyph strokes (1,441 px) as a region behind the text, so its Text and Ratio are empty. The image shows white on black; that is a visual observation, not a measured ratio. The helper's region test cannot separate large glyphs from a box.

Caveats: GitHub's Windows runner only, with the displays and the scale set by the drive. Not covered by this drive: the installed package, ARM64, Narrator, 200% scale and the light theme. Not verified: the live 1.0.0 package and the Store-signed package.

## Large title in High Contrast #2 measured (2026-12-31)
The shared helper (`tools/uitest/FoundryContrast.psm1`) read any large blob of one colour as a page region. The white glyphs of the title "Port Doctor" at 150% in High Contrast #2 form large blobs, so the title was a region and not measured (the section above). The region rule now needs solid blobs (at least nine tenths of their bounding box) covering half of a colour's pixels, or one or two blobs of it: that is a page gap, a box or an irregular page area. Large text is many glyph blobs, so it is measured. The change is test tooling only; no app code changed.

Run: [52939810253](https://github.com/RunLumi/windows-foundry/actions/runs/52939810253), `ui-capture.yml` with `drive=apps/port-lens/tests/ui/text-background.ps1`, on head 27055a1 (the pull request branch). Conclusion success; all eight gates passed, and the drive's self-test passed.

Result (report only, compared with run 52800720863):
- The title in High Contrast #2 at 150% is measured in all three states: white text (#FFFFFF) on black (#000000), 21:1. Before the change it was the region #FFFFFF (1,441 px) and not measured.
- 182 rows with a fixed name (the labels, buttons and the status text) have the same surround, background, region, text and ratio as in run 52800720863. 71 rows are live endpoint text from the runner, which differs from run to run, so they are not compared by name.

Not verified: the installed packages with this change (`msix-package.yml` was not re-run), ARM64, Narrator, 200% scale and the light theme. The live 1.0.0 package does not contain the change.

## Text behind each label on the installed test packages (2026-12-31)
Drive: `apps/port-lens/tests/ui/text-background.ps1`, with the same gates and report as the section above. It now takes `-AppUserModelId` as `theme-gates.ps1` does, so `tools/msix-smoke.ps1 -Drive` runs it against the installed test package (`msix-package.yml` with `drive=apps/port-lens/tests/ui/text-background.ps1`). Without the argument it still launches `-Exe`, which is how `ui-capture.yml` runs it.

Runs, head `430c399` (test flavor; the packages are signed by the test certificate):
- [52841723811](https://github.com/RunLumi/windows-foundry/actions/runs/52841723811), `msix-package.yml`. Installed x64 package (job `package (win-x64)`): the drive exited 0 and all eight gates passed, with 0 problems and three states each; the smoke test passed the signature, install, launch, in-place update 1.0.0.0 to 1.0.1.0, launch and uninstall. Installed ARM64 package (job `smoke-arm64`): the same eight gates and the same smoke steps passed. The x64 job's WACK result was PASS overall, with one optional test failing ("Blocked executables"); not analysed.
- [52841730338](https://github.com/RunLumi/windows-foundry/actions/runs/52841730338), `ui-capture.yml`, published exe with `-Exe` only: the drive exited 0 in 133.2 s and all eight gates passed.

Result (report only), the same in all three runs: every measured label is at least 5.27:1 against the colour behind it, and none is below 4.5:1. The lowest is High Contrast White at 100%, "Loopback or wildcard address" (5.27:1). The title "Port Doctor" in High Contrast #2 at 150% is not measured in any state (its large white strokes read as a region), as in the section above. The installed runs' drive output is kept as CI artifacts of run 52841723811: `msix-test-port-lens-1.0.0-win-x64` (its `drive/` folder) and `msix-smoke-arm64-port-lens-1.0.0` (`drive/`, with the PNGs). Their `text-background.md` tables match the job-log summary. Correction, 2026-12-31: the 04:12 entry said the output was not uploaded; both artifacts were downloaded and checked. The ui-capture artifact `ui-capture-port-lens` keeps the published run's `text-background.md`.

Caveats: test-signed packages on GitHub's Windows runner, not the Store package. The live 1.0.0 package does not contain this test. Report only: whether the boxes behind the labels are wanted is still the owner's decision. Not covered: Narrator, 200% scale and the light theme. The large title is measured on the published exe since the helper fix (section above), but not in these installed runs.
