# UI test tools

Shared PowerShell for driving Windows Foundry apps through UI Automation. Use it instead of copying helpers into each app's drive script.

## Module: `FoundryUi.psm1`

| Function | Purpose |
| --- | --- |
| `Start-FoundryApp -Exe <path> [-AppUserModelId <PackageFamilyName>!App] [-Credential <pscredential> -WorkingDirectory <folder>] [-Activate <scriptblock>]` | Start the app, wait for its window, return `{ Process, Window, StartupMs }`. With `-AppUserModelId`, an installed MSIX app is started through its activation, so it runs with its package identity. With `-AppUserModelId` and `-Activate <scriptblock>`, the scriptblock performs the activation instead of the shell call (for example in a standard account's worker session, see `FoundryAccount.psm1`); the process and window are still found here. With `-Credential` alone, the app runs as that local user; it inherits the caller's environment, so pass that user's TEMP and LOCALAPPDATA in `-Environment` |
| `Maximize-FoundryWindow $app` | Maximize the window. On GitHub's runner a new window is 754 px wide, where the command bar moves commands into its overflow menu |
| `Find-FoundryElement $app <AutomationId>` | Wait for a control by AutomationId (`-ByName` for Name) |
| `Set-FoundryValue` / `Get-FoundryValue` | Value pattern set and get (falls back to Name) |
| `Invoke-FoundryButton` | Invoke pattern |
| `Wait-FoundryText $app <id> <regex>` | Wait until a status or output matches (`-Not` to wait until it stops) |
| `Get-FoundryAccessibilityIssues $app` | Interactive controls with no accessible name |
| `Save-FoundryWindowImage $app <png>` | Window-only screenshot (covering windows excluded) |
| `Set-FoundryAppTheme` / `Restore-FoundryAppTheme` | Switch the per-user light/dark app theme |
| `Stop-FoundryApp $app` | Stop the process |
| `Close-FoundryApp $app` | Close the window as a user does (`CloseMainWindow`) and wait for the process to exit; throws if it stays open |
| `Wait-FoundryEnabled $app <AutomationId>` | Wait until a control is enabled (a command that a batch disables while it runs) |
| `Send-FoundryKey $app Tab [-Shift] [-Ctrl] [-Alt]` / `Send-FoundryText $app <text>` | Real key presses (SendInput) for keyboard-only drives; refuses unless the app's window is in the foreground; before it refuses, it tries activation, and on GitHub Actions also closes a first-run sign-in page and stops a WWAHost process that holds the foreground, closes an open Search flyout or Start menu with Escape (and stops it if that fails), minimizes the runner image's own `wsl.exe` console, and prints each of these actions; then clicks the app's own caption (only on that window). The failure names the window in front |
| `Get-FoundryFocus $app` | The focused element (id, name, type, rectangle, owning process name) and whether focus is still inside the app |
| `Restore-FoundryFocus $app` | After another process took focus: brings the app back without sending a key and returns the focus read again. Use it before choosing the next key, not a count of Tab presses (port-lens `keyboard-only.ps1`, 2026-12-30) |
| `Invoke-FoundryFocusDrill $app` | Test only: makes the taskbar the foreground window and reports whether focus left the app, so a drive can check `Restore-FoundryFocus` |
| `Get-FoundryElementBox $element` | An element's bounding rectangle in physical pixels (`Left`, `Top`, `Right`, `Bottom`, `Empty`) |
| `Get-FoundryWindowFrame $app` | The visible window's DWM frame in the same form, without the invisible resize border |
| `Test-FoundryBoxInside $box $container` | True when a box lies fully inside a container, with a 2 px tolerance; an empty box is never inside |
| `Get-FoundryScrollAncestor $element` | The nearest ancestor that scrolls, for checks that a field is whole inside its panel |
| `Get-FoundryTextElements $app $window` | The window's text elements (ControlType Text) that have a name, are on screen and lie inside the frame from `Get-FoundryWindowFrame`; boxes are in the window image's pixels, for `Get-FoundryTextBackground` |

Give every control an `AutomationProperties.AutomationId` and an accessible name; drive scripts and the capture both depend on them.

## Module: `FoundryContrast.psm1`

Windows high contrast and colour checks, used by `apps/local-ai-workbench/tests/ui/themes.ps1`. It changes per-user settings, so a drive calls it only on GitHub Actions or with `-AllowSystemChanges`. Pair it with `Save-FoundryWindowImage`, which writes the PNG that `Test-FoundryPalette` and `Get-FoundryMedianLuminance` read.

| Function | Purpose |
| --- | --- |
| `Set-FoundryHighContrastScheme -Scheme <name> -ThemeFile <file.theme>` | Turns high contrast on with a Windows scheme. Returns `Applied` (the window and window text system colours equal the theme file's values), `Method`, `Recorded` and the colours seen and expected |
| `Get-FoundryHighContrast` / `Set-FoundryHighContrast -On <bool> [-Scheme <name>]` | Reads and sets the high contrast state |
| `Get-FoundryHighContrastRegistry` / `Set-FoundryHighContrastRegistry` / `Restore-FoundryHighContrast -On <bool> -Registry <values>` | The per-user scheme values, and putting back what a drive found |
| `Get-FoundryPalette` / `Get-FoundrySysColor -Index <n>` | The system colours that high contrast schemes set, as 0xRRGGBB |
| `Get-FoundrySchemeColors -ThemeFile <file.theme>` | The Window and WindowText values a theme file lists |
| `Test-FoundryPalette -Path <png> -Width <px> -Palette <colours>` | `OffPalette`: the share of pixels that are neither a palette colour nor a blend of two. `FilledOffPalette`: the share of pixels in filled areas (a 3 x 3 block) of another colour |
| `Get-FoundryMedianLuminance -Path <png>` / `Read-FoundryPixels -Path <png>` | Median relative luminance (0 to 1) and the BGRA pixels of a PNG |
| `Get-FoundryTextBackground -Path <png> -Width <px> -Height <px> -Texts <boxes> [-Margin 4] [-InkTolerance 24] [-TextTolerance 24]` | For each element box (`Left`, `Top`, `Right`, `Bottom`, `Name`): `Surround`, the most common colour on the box's border; `Left`..`Bottom` of the ink, the smallest box around the pixels that differ from `Surround` (the text, and any box behind it); `Background`, the most common colour inside the ink (`BackgroundShare` is its share); `Text`, the most common colour inside the ink that contrasts with it (`TextPixels` counts it; null when there is a region); `Ratio`, the WCAG contrast ratio; `Outside`, the colour of a ring around the ink (`RingShare` is its share); `Region` and `RegionPixels`, a colour other than the background that makes up a page area: solid blobs (at least nine tenths of their bounding box) of at least 2% of the ink (100 px at least) that cover half its pixels, or one or two such blobs, such as a page gap or a box. Large text is many glyph blobs and is measured; a text of one or two large glyphs can read as a region. The element is then not measured (`Text` and `Ratio` are null). Reports only; it decides nothing. Known limit: when glyphs cover half the ink, `Background` reads as the text colour |
| `Get-FoundryContrastRatio -Foreground <0xRRGGBB> -Background <0xRRGGBB>` | The WCAG contrast ratio (1 to 21), to two decimals |
| `Test-FoundryTextBackgroundSelfTest -Path <png>` | Self-test of `Get-FoundryTextBackground` on a synthetic 200 x 100 PNG with known values (gray #808080 behind white at 3.95:1 on the box; black behind white at 21:1 on the window; white rings on black, measured at 21:1; gray behind a black region and behind a black comb, reported as regions and not measured). Returns `Problems` (empty when correct) and `Rows`. The drive `apps/local-ai-workbench/tests/ui/text-background.ps1` runs it first |

`file-organizer`'s `tests/ui/themes.ps1` keeps its own copy of these helpers. Move it onto this module when that drive next changes.

## Module: `FoundryAccount.psm1`

For drives that must run an app as an ordinary user: `apps/file-organizer/tests/ui/networking-blocked.ps1 -StandardUser` (published exe, or with `-AppUserModelId` the installed package, which `networking-blocked-installed-standard-user.ps1` calls), `outbound-traffic.ps1 -StandardUser` (published exe, or with `-AppUserModelId` the installed package) and `outbound-traffic-installed-standard-user.ps1`. Every function except `Get-FoundryProcessUser` needs an elevated session. Run it on PowerShell 7 (`pwsh`): creating the password uses `RandomNumberGenerator.GetInt32`, which Windows PowerShell 5.1 does not have.

| Function | Purpose |
| --- | --- |
| `Assert-FoundryElevated [-Reason <text>]` | Throws unless the session is an administrator |
| `New-FoundryStandardAccount -Tag <8 lowercase hex>` | Creates `FoStd<Tag>`, which is not an administrator, with a random password that is kept in memory and never printed. Returns `Name`, `Credential`, `Profile` and `LocalAppData`; the profile folder appears at the account's first logon |
| `New-FoundryAccountWorkspace -Exe <path> -Tag <tag> -Account <name> [-Prefix <text>]` | Makes `%ProgramData%\<Prefix>-<Tag>` with `app`, a copy of the exe's folder that the account can read, and `work`, which it can modify. Returns `Root`, `AppDir`, `Exe` (the copy) and `Work` |
| `New-FoundryAccountSandbox -Tag <tag> -Account <name> [-Prefix <text>]` | Makes `%ProgramData%\<Prefix>-<Tag>` with `work`, `results` and `control` (each the account can modify; `control\jobs` holds the jobs). Nothing is copied, for a package installed for the administrator. Returns `Root`, `Work`, `Results` and `Control` |
| `Start-FoundryAccountSession -Account <object> -Sandbox <object>` | Starts a worker process as the account (`-Credential`) that stays logged on until `Stop-FoundryAccountSession`. Returns `Account`, `Sandbox`, `Process` and `Sequence` |
| `Invoke-FoundryAccountJob -Session <object> -Name <text> -Text <script> [-TimeoutSeconds 600]` | Runs a script in the worker, in order, and returns its status `{ ok, error }`. Do not use `exit` in a job: it would end the worker |
| `Stop-FoundryAccountSession -Session <object>` | Asks the worker to finish, waits up to 20 s and stops it if needed |
| `Register-FoundryPackageForAccount -AppUserModelId <PackageFamilyName>!App -Session <object>` | Registers the administrator's installed package and its dependencies, dependencies first, for the account from their installed folders (`Add-AppxPackage -DisableDevelopmentMode -Register`). Returns `Ok`, `Registered` (the full names this call registered) and `Error`; packages the account already had are left alone |
| `Unregister-FoundryPackageForAccount -Registration <object> -Session <object>` | Removes, for the account, what `Register-FoundryPackageForAccount` registered, the app first. Returns `Ok`, `Removed` and `Error` |
| `Invoke-FoundryPackageActivation -AppUserModelId <PackageFamilyName>!App -Session <object>` | Starts the package's app through the shell in the account's worker session; pass it to `Start-FoundryApp -Activate` |
| `Grant-FoundryAccountFolder -Path <folder> -Account <name> -Access Read\|Modify` | Grants the rights on a folder and everything under it (`icacls`) |
| `Get-FoundryProcessUser -ProcessId <id>` | The account name that owns a process |
| `Remove-FoundryStandardAccount -Account <object>` | Removes the account and its profile folder; returns `accountRemoved` and `profileRemoved` |

An installed app is started for a standard account with `Start-FoundryApp -AppUserModelId <pfn>!App -Activate { Invoke-FoundryPackageActivation -AppUserModelId <pfn>!App -Session $session }`, after `Start-FoundryAccountSession` and `Register-FoundryPackageForAccount`. Every step for the account runs as a job in that one worker, which stays logged on: a short `-Credential` process ends its logon session, and removing a package then failed with "a user was logged off" (MSIX run 51638037185). A published exe is started with `Start-FoundryApp -Credential -WorkingDirectory`.

## Module: `FoundryNetwork.psm1` (socket watch)

Records every TCP connection and UDP endpoint owned by the watched processes, by polling the IP Helper owner-PID tables on its own thread (no admin rights). The outbound-traffic drives use it.

| Function | What it does |
| --- | --- |
| `Start-FoundrySocketWatch [-IntervalMs 5]` | Starts the poller (call once per drive) |
| `Watch-FoundryProcess -Id <pid>` | Attributes this process's sockets from now on; watch a process as soon as it starts |
| `Unwatch-FoundryProcess -Id <pid>` | Stops attributing this process's sockets from now on; sockets already recorded are kept |
| `Get-FoundrySockets [-ProcessId <pid>]` | Sockets recorded for one process (0 or none: all). Each has `Protocol`, `Pid`, `Local`, `Remote`, `RemoteAddress` (null for UDP), `State`, `FirstSeen`; `ToString()` gives `TCP pid N local -> remote STATE` |
| `Get-FoundryWatchStats` | Poll count, mean poll interval in ms, and any watcher error |
| `Stop-FoundrySocketWatch` | Stops the poller; throws if it failed, so a failed watch is never reported as "no traffic" |

Limits to state with any result: a connection that opens and closes within one poll can be missed (the mean poll interval is recorded in each summary); only watched processes are attributed; DNS lookups run in the Windows DNS Client service; child processes are not watched. The module does not block the network.

## Module: `FoundryDisk.psm1` (marker search and file snapshots)

Checks a release claim such as "never saved to disk": a run puts a fresh marker into the app, then searches the user's data folders for it as UTF-8 or UTF-16LE bytes. `Get-FoundryFingerprint` names a marker in a log without printing it. The walk does not follow junctions or symbolic links; a folder it cannot list is counted, never skipped silently. Used by `apps/clipbox/tests/ui/no-disk-no-upload.ps1`.

| Function | What it does |
| --- | --- |
| `New-FoundryMarker [-Prefix <letters>]` | A marker unique to one run: the prefix, a dash and 32 hex digits |
| `Get-FoundryFingerprint <text>` | The first 12 hex digits of its SHA-256, for logs |
| `Get-FoundryScanRoots` | Local and roaming app data (TEMP is inside local app data), Documents, Desktop and Downloads, without folders nested in another root |
| `Find-FoundryMarkerFiles -Roots <folders> -Markers <texts> [-Exclude <folders>] [-MaxBytes 16MB]` | `Hits` (paths only), `Searched`, `Bytes`, `Unreadable`, `OverSizeLimit` (listed, not read) and `UnreadableFolders` |
| `Get-FoundryTreeSnapshot -Roots <folders> [-Exclude <folders>]` / `Compare-FoundryTree -Before <s> -After <s>` | Size and write time of every file, and the files `Created`, `Changed` and `Removed` between two snapshots |
| `Get-FoundryClipboardText` | The clipboard's text, read by a separate Windows PowerShell STA process |

Limits to state with any result: the search reads files only, not memory, the registry, the page file or other programs' clipboard history; a copy that is compressed or encrypted does not match; files over the size limit are not read; other programs can change the scanned folders during a run, so changes are listed, not attributed.

## Module: `FoundryDisplay.psm1` (DPI scale and display mode)

Changes the primary display for the rest of the drive. Use it only on a machine where that is acceptable: GitHub's runner, or your own PC for a short run. For a block that needs both, use `Invoke-FoundryAtDisplayScale` (below), which restores the scale and the mode in `finally` blocks. `file-organizer`'s `dpi-scale.ps1` and `dpi-scale-gates.ps1` use it.

| Function | What it does |
| --- | --- |
| `Get-FoundryDpiScale` | The primary display's scale as `Percent`, with its `Recommended` scale and the relative values the API reports (`MinRel`, `CurRel`, `MaxRel`) |
| `Set-FoundryDpiScale -Percent <100 to 500>` | Sets the scale and waits until the API reports it. Returns the previous percentage. Throws when the display's range does not allow it |
| `Get-FoundryDisplayModes` | Every mode the primary display lists, with `Width`, `Height`, `BitsPerPixel` and `Frequency` |
| `Set-FoundryDisplayMode -Width <w> -Height <h>` | Changes the mode for this session only (nothing is written to the registry). Returns an object for `Restore-FoundryDisplayMode` |
| `Restore-FoundryDisplayMode -Change <object>` | Puts back the mode that `Set-FoundryDisplayMode` replaced |
| `Invoke-FoundryAtDisplayScale -Width <w> -Height <h> -Percent <p> -ScriptBlock <block>` | Runs the block at that mode and scale, then restores both in `finally` blocks, even when the block fails; the block's failure is thrown again afterwards. Throws before the block when the display does not list the mode or does not allow the scale |

The scale range depends on the mode. On the runner's 1024 x 768 mode Windows offers up to 125%; on 1920 x 1080 up to 175%. The runner lists no mode larger than 1920 x 1080, so 200% is not reachable there. Read `Get-FoundryDpiScale` before you set a scale.

## Module: `TelemetryCapture.psm1` (release-candidate telemetry)

For the release-candidate drives (`outbound-release-candidate.ps1` of an app). `Start-TelemetryCapture` and `Stop-TelemetryCapture` run a loopback HTTPS capture; `New-TelemetryTestCertificate` and `Set-TelemetryTestTrust` trust a test certificate for the current user only while a drive runs; `Open-IngestEnvelope` decrypts the factory wire format with the run's key; `Test-IngestBatch -ExpectedApp <appId> -Canaries <text>` checks the allowlist (lifecycle events, numeric properties, identifier text, no canary text). `Invoke-TelemetrySelfTest` runs the decryptor against `libs/Foundry.Telemetry.Tests/vector.json` and invalid batches on any PC. It runs on GitHub's Windows runner only, because it trusts a certificate.

## Capture: `capture.ps1`

`pwsh tools/uitest/capture.ps1 -Exe <app.exe> -Out <folder> [-Drive <script.ps1>] [-FailOnAccessibility]`

Writes light and dark screenshots, time to first window, an accessibility list, an optional drive-script log, `report.json` and `summary.md`.

## From macOS or Linux (agents without Windows)

```sh
gh workflow run ui-capture.yml --ref <branch> -f slug=<app-slug> [-f drive=apps/<slug>/tests/.../drive.ps1]
gh run watch "$(gh run list --workflow ui-capture.yml --limit 1 --json databaseId --jq '.[0].databaseId')"
gh run download <run-id> -n ui-capture-<app-slug> -D /tmp/ui-<app-slug>
```

Then read `summary.md` and look at the PNGs. Hosted runners are Windows Server 2025 at 100% scale, so this does not replace the DPI, high-contrast and Narrator checks on a real Windows 11 PC.
