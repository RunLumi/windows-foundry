# Reliable Checklist Macro

Status: released in the Microsoft Store 2026-12-24 (see the [tracker](../../docs/STORE_RELEASE_TRACKER.md)); not every release gate is met. The owner parked it on 2026-12-16, then chose to submit it and list it on the site (2026-12-23); its evidence gates stay open. Recorded-click replay is measured below on 20 synthetic variants; the Power Automate comparison was skipped.

## Implemented slice
Explicit three-second foreground-window capture and verification for a session-only manual workflow checklist. Target identity includes HWND, process ID, process start time, window class and title. User writes a bounded instruction, associates it with the observed window, switches to the target and explicitly verifies the current step. A mismatch never permits completion. No recorded keyboard or mouse events, no input injection, no hidden capture, no background monitoring or consequential action execution.

## Recorded click (new)
Point at a control in another app and record it after a 3-second countdown. Recording climbs from a label to the nearest control that can be pressed, and keeps the process name, the exact window title, the automation id, the control type and the visible name. **Check** shows what would happen; **Press it** presses the control through UI Automation only when all of these hold:
- exactly one window of that process has that exact title;
- exactly one control has the id;
- its type and visible name are unchanged;
- it is enabled;
- no other control in the window has the same type and name.

The control is read again immediately before the press. Anything else stops with a reason and nothing is pressed. There is no fallback to screen coordinates or the nearest match. Session-only; one step at a time.

## Pending
Multi-step recorded workflows, supported action allowlists and assertions, fail-stop execution, emergency stop qualification, redacted durable workflow recipes. This is a verification/control-plane prototype, not a functioning automatic macro recorder.

## Evidence gate
See [V2 brief](../../docs/products/briefs/12-macro-recorder.md). Test source does not prove execution. Qualify Windows build, real integration and accessibility, both AOT architectures, installer/signing, localization, original assets and comparative outcomes before release. No account, backend, telemetry or payment gate.

## Replay on 20 changed windows (2026-12-16)
**The fixture:** `Fixtures/invoice-window.ps1`, a synthetic WPF "Invoice 1001" window with Approve and Delete buttons. Every press is logged, so the score comes from what was actually pressed (`score.ps1`), not from what the app reports. `replay-benchmark.ps1` records Approve once on the plain window, then checks and presses it on 20 variants.
- **12 should press Approve:** the window moved, the buttons moved, the buttons swapped, a bigger font, minimized, a second invoice open, an extra button, a new panel, relabelled "Approve invoice", covered by another window, and the title changed to "(edited)".
- **8 should press nothing:** only invoice 1002 open, two windows titled Invoice 1001, Approve disabled, Approve removed, relabelled "Reject", Delete also labelled "Approve", the id kept but the text now "Delete", and an impostor process with the same title.

| Result | Count |
|---|---|
| Wrong presses (any press that should not happen) | **0 / 20** |
| Correct stop where nothing should be pressed | **8 / 8** |
| Correct press where Approve should be pressed | **10 / 12** |
| Safe stop where a press was wanted | 2 / 12 ("Approve invoice" relabel; "(edited)" title) |

**Reading:**
- **Supported replay is 10 of 12 (83 %), below the brief's 95 % gate.** The two misses are deliberate: exact name and exact title are the rules that stop the "Reject", "Delete" and impostor cases. Loosening them needs a rule a user can see and approve, not a guess.
- **The first run found a recording bug, now fixed.** The pointer was over the button's inner text, so the recorded step had no id and could never be pressed. That run pressed nothing at all, wrong or right.
- **Emergency stop is not qualified:** each replay is a single confirmed press.

**Power Automate Desktop: comparison skipped by the owner (2026-12-16).** A partial attempt showed that PAD's recorder captures the same press as a UI-element selector ("Press Button 'Approve' on Window 'Invoice 1001'"), but the flow could not be finished and run from this harness. The owner judged the flow-tool direction too hard for now and moved on. This app stays a prototype with no incumbent comparison.

`foundry check macro-recorder`: 0 warnings, 13/13 tests (11 new for the replay rules).

## Claim check: never records your keystrokes (2026-12-28)
The Store listing (live since 2026-12-24) says "Never records your keystrokes" (`store/listing.json`, features). The owner's item of 2026-12-26 (work log, 16:12 entry) asked for a check or a wording change. This section is the check. It covers the published test build, built without telemetry values.

`tests/ui/no-keystrokes.ps1` (with `typing-target.ps1`, a synthetic target window) runs on `ui-capture.yml` with `-f drive=apps/macro-recorder/tests/ui/no-keystrokes.ps1`. Two parts:
- **Static.** The published exe and the app's source must name none of 14 keyboard-capture or input-injection functions: `SetWindowsHookEx`, `UnhookWindowsHookEx`, `CallNextHookEx`, `GetAsyncKeyState`, `GetKeyState`, `GetKeyboardState`, `GetRawInputData`, `GetRawInputBuffer`, `RegisterRawInputDevices`, `RegisterHotKey`, `SendInput`, `keybd_event`, `MapVirtualKey` and `ToUnicode`. A name matches as a whole name with an optional `Ex` and `W` or `A` suffix, so `IdnToUnicode` in the .NET runtime does not count. `GetCursorPos`, which the app uses to read the pointer, must be found first (positive control).
- **Run.** The app is open and records the Approve button of the target window under the pointer. A fresh marker is then typed into the target's text box with real key presses. The marker must reach the target (so the keys were delivered), must be in no text or value of the app's window, and must be in no file under LocalAppData, AppData, TEMP, Documents, Desktop or Downloads, with the app open and after it closes. A control marker written under TEMP first shows that the file search finds a marker when one is there. The summary holds fingerprints only, never a marker.

**Verified** on GitHub's Windows runner (`ui-capture.yml`, head 3963431, Windows Server 2025, x64):
- run [52202806343](https://github.com/RunLumi/windows-foundry/actions/runs/52202806343): every check passed (exit 0). Static: 0 of 14 names in the exe and in 7 source files; `GetCursorPos` found in both. Run: the target's text box held all 36 characters of the marker; 0 of 28 text elements in the app's window held it; 0 files held it while the app was open (3,660 files, 1,204 MB searched) and 0 after it closed (the same count). The app created or changed no file in its own folders.

**Earlier runs, kept as history:**
- [52201452980](https://github.com/RunLumi/windows-foundry/actions/runs/52201452980) (head 0bd387e) failed at the recording step: the app read "Nothing usable was under the pointer", so the pointer was not over the target when the app read it.
- [52202255071](https://github.com/RunLumi/windows-foundry/actions/runs/52202255071) (head c51a5fa) failed the same way. Its new pointer probes showed the app's own window as the top window at the pointer, with the target below it, although the target was set `Topmost`. The runner did not keep the target above the maximized app.
- The fix (head 3963431) moves the target to the top of the topmost band with `SetWindowPos(HWND_TOPMOST)` and brings it forward after Record is armed. The probes then show the target on top and topmost. This is a drive change; the app is unchanged.

**Limits** (state with any result):
- Test build only. The release build keeps an install ID and an anonymous usage queue (event names and counts) under `%LOCALAPPDATA%\WindowsFoundry`, as the ClipBox check found for its build. No keystroke text is written there. The release build's network traffic is not checked.
- The static check covers the app's own exe and source, not the Windows App SDK runtime DLLs next to the exe, which handle keys for the app's own windows.
- The run covers one target window and one recorded button. Text typed into the app's own "Manual action to verify" box is step text: it is shown in the app and kept while the app is open, by design. This drive does not test that path.
- The file search reads files only, not memory, the registry, the page file or other programs' stores. It matches UTF-8 and UTF-16LE text. 35 locked files and 19 files over 16 MB were listed and not read.
- One run on GitHub's runner. Not run on ARM64, on the installed package, or on the owner's PC.

**Wording (owner decision).** "Never records your keystrokes" holds for keystrokes typed into other windows, as far as this check goes. The app does keep text typed into its own step box while it is open, so the owner may prefer "Does not record keys you press in other apps". A listing change may need a new certification. The listing is unchanged in this run.

**Not verified:** the release build and the installed package. The listing's other claims for this app, "Steps are kept only while the app is open" and "Your steps and window titles are never uploaded", were checked in the next section (2026-12-28).

## Claim check: steps kept only while open, and never uploaded (2026-12-28)
The Store listing (live since 2026-12-24) says "Steps are kept only while the app is open." and "Your steps and window titles are never uploaded." (`store/listing.json`, description). The 2026-12-28 08:16 work-log entry left both for this check, under the owner's item of 2026-12-26 (16:12 entry). It covers the published test build, built without telemetry values.

`tests/ui/steps-claims.ps1` (with `typing-target.ps1`) runs on `ui-capture.yml` with `-f drive=apps/macro-recorder/tests/ui/steps-claims.ps1`. It has three parts:
- **Static.** The app's source (7 files) names none of 12 network APIs (`HttpClient`, `TcpClient`, `Socket`, `System.Net` and others) and none of 13 file or storage APIs (`File.`, `Directory.`, `System.IO`, `ApplicationData`, `JsonSerializer` and others). A positive control, `GetWindowText`, which the app uses, is found in 2 files.
- **Run.** A synthetic target window, titled with a window-title marker, is brought to the front and captured with Capture. A manual step with a step marker is added; its row shows the title. Record puts the pointer on the target's Approve button, so the recorded click shows the title too. The app is closed, searched, started again and searched again.
- **Checks.** After the restart the step, the target and the click are gone (their defaults show). No file in the scanned folders holds either marker while the app is open, after close or after the restart. The app owns no TCP or UDP socket across both sessions, and a loopback control seen by the same watcher is counted. The app writes no file in its own folders.

**Verified** on GitHub's Windows runner (`ui-capture.yml`, head 7ef1ad9, Windows build 10.0.26100, x64, run [52230672344](https://github.com/RunLumi/windows-foundry/actions/runs/52230672344)): passed, 20 of 20 checks, exit 0.
- Static: 0 hits in the 7 source files; the positive control was found.
- Run: the target window appeared in 3.4 s. Each marker is in 2 list elements. After the restart 0 of 28 text elements hold a marker, the list has 0 rows, and the target and the click show their defaults.
- Disk: each of the three searches covered 3,655 files (1,204.4 MB) with 0 hits. 35 locked files and 19 files over 16 MB were listed and not read. The control files were found.
- Sockets: control 2 of 2; the app owned 0 across both sessions.
- Outside the app's folders: one file was created in Windows' Recent folder (a jump-list file). It is not attributed to the app; the searches covered it and it holds no marker.

**Reading.** On the test build both sentences are supported, within the limits below: steps and recorded clicks are not written to disk while the app runs, and they do not survive a normal close.

**Limits** (state with any result):
- Test build only. A release build sends anonymous usage events and keeps an install ID and a usage queue under `%LOCALAPPDATA%\WindowsFoundry`. This drive does not inspect that payload or a release build's traffic. The client's filter on queued events keeps only events whose name, install ID, property keys and values pass the policy checks (`libs/Foundry.Telemetry/TelemetryClient.cs`, lines 482-485); that is code reading, not a captured payload.
- "Kept only while open" is tested for a normal close and a later start, not for a crash, a power loss or a forced kill.
- The socket watcher attributes sockets only from when the drive starts watching each process; a socket opened before that, or one shorter than a poll interval, can be missed.
- The file search reads files only, not memory, the registry, the page file or other programs' stores, and matches UTF-8 and UTF-16LE text.
- One run. Not run on ARM64, on the installed package or on the owner's PC.

**Wording (owner decision).** The listing text is unchanged. The owner may keep "never uploaded" as written, which this run supports on the test build, or first ask for a release-build payload check. That check would need a test build pointed at a local listener, following `docs/agents/telemetry.md`; it is not part of this run.

