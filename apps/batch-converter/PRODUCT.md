# Marketplace Delivery Converter

Status: released in the Microsoft Store 2026-12-24, version 1.0.1 live (first seen 2027-01-01; see the [tracker](../../docs/STORE_RELEASE_TRACKER.md)); not every release gate is met. Competitor runs (Caesium, NConvert, XnConvert) were recorded on an earlier build and have not been repeated on this one; see [Competitor comparison](#competitor-comparison-recorded-on-an-earlier-build-2026-12-16).

## Implemented slice (2026-12-15): verified delivery against a saved contract

**Contract.** The user declares a delivery contract and can save or load it as a versioned JSON file (`windows-foundry/delivery-contract@1`). Saving again increments the revision. Unknown keys are rejected, so a typo cannot silently drop a rule. The contract sets:
- maximum width and height;
- **Fit** (within the maximum) or **Pad** (exactly the maximum, content centred on a background colour);
- the minimum longest side of the content;
- the maximum decimal KB;
- the background used for transparency and padding;
- an output name pattern (`{name}`, `{index}`, `{index:000}`).

**Inputs.** JPEG, PNG, BMP, TIFF and GIF, plus WebP and HEIC when the Windows codec is installed. Top-level files only, at most 250 per batch.

**Pipeline**, using only built-in Windows imaging plus managed code:
1. Decode with EXIF orientation applied and colour-managed to sRGB.
2. Resize with a managed area-average filter. Images are never upscaled.
3. Flatten transparency onto the background colour and pad.
4. Search JPEG quality from 0.98 down to the 0.45 floor and keep the highest measured quality under the byte limit.
5. If even the floor does not fit, **reduce the content size step by step (×0.85), never below the contract's minimum**, and record the reduction.

Inputs smaller than the minimum are reported as INFEASIBLE and never upscaled.

**Verification.** Every output is checked by an **independent JPEG parser** (`JpegInspector`, managed, not the Windows codec):
- frame size;
- components (RGB or greyscale only);
- end marker;
- no EXIF, XMP, IPTC or comment;
- no embedded profile;
- byte count.

The check runs once before writing and again **after reading the file back from disk**. A failing file is never written, or is removed. Outputs go to a new directory with `CreateNew` and are never overwritten; a name collision fails. Originals are only opened for reading.

**Output folder.** Contains `delivery-manifest.csv` and `delivery-contract.json` (the exact contract used). The manifest lists:
- source and output SHA-256;
- result: PASS, FAIL, INFEASIBLE or SKIPPED;
- canvas and content size, bytes and quality;
- notes, with spreadsheet formulas neutralised.

It claims compliance with the declared rules only, not marketplace acceptance.

## Evidence (Windows 11 Pro 26200 x64)

**Synthetic benchmark** (`BatchConverter.WindowsTests`): 200 generated images written by the real Windows encoders. The mix:
- photo-like JPEG;
- high-entropy noise PNG;
- transparent product PNG;
- EXIF-rotated JPEG (orientations 3, 6 and 8);
- tiny images;
- panoramas and tall images;
- greyscale content;
- BMP, TIFF and GIF;
- sharp text.

Two contracts:
- Fit 1600 / 500 KB / minimum 500;
- Pad 1000×1000 white / 150 KB / minimum 400.

Results:

| Contract | PASS | Infeasible (too small) | PASS outputs violating contract or pixel truth | Feasible converted | Time |
|---|---|---|---|---|---|
| Fit 1600 / 500 KB / min 500 | 178 | 22 | **0** | 178/178 | ~71 ms/image |
| Pad 1000 white / 150 KB / min 400 | 178 | 22 | **0** | 178/178 | ~57 ms/image |

Pixel truth was checked on each decoded output:
- orientation markers in the correct corners;
- transparent areas equal to the background;
- padding equal to the background;
- aspect ratio preserved.

Originals were byte-identical afterwards (SHA-256). An impossible contract (3000×3000 / 40 KB / minimum 800 on noise) FAILS with the measured size, and nothing is written. These fixtures are self-authored.

**App drive** (UIA, release x64): 0 unnamed controls. Save, save again (revision 2), an invalid colour refused, and load all worked. Results on a four-image batch:
- the transparent PNG became 1000×1000 on white;
- the noise texture's content was reduced to 614 px to fit 150 KB;
- the 300 px thumbnail was reported INFEASIBLE;
- the manifest and contract were written, and the originals were unchanged.

**Negative results and fixes:**
- **The first benchmark run converted only 159/178 feasible images.** Quality alone at the 0.45 floor could not bring noise or sharp-text images under 500 KB at 1600 px. Fixed by content reduction down to the contract minimum.
- The first run also reported 22 violations. These were a harness bug: greyscale fixtures carry the markers as luminance.
- The WinRT encoder rejects `Gray8` input, so the "greyscale" fixtures are greyscale content in RGB files. A true 8-bit grey source file is not yet tested.
- A UIA drive from an STA PowerShell thread deadlocked on the first `SetValue`. It works from MTA. This is a harness issue, not an app issue.

## Damaged sources and the comparison fixture (2026-12-19)

Ported from the unmerged comparison branch `products/delivery-converter-verified` onto this pipeline. Only the evidence, the fixture scripts and the source cases were taken; that branch's second conversion path in the window code was not.

**Bug found in this pipeline and fixed.** Windows imaging decodes a truncated JPEG without an error and fills the missing rows. The output check only looked at the *output*, so a damaged photo became a clean, compliant JPEG marked PASS. A new regression test reproduced it before the fix: 2 of 2 truncated sources (40% and 90% of the file kept) were delivered. Every source with JPEG contents, whatever its name, is now parsed by `JpegInspector` before decoding. If the structure is incomplete, the result is FAIL: "Source JPEG is damaged or incomplete (…). No output written."

**New regression tests** (`BatchConverter.WindowsTests/SourceCaseTests.cs`, synthetic images from the Windows encoders):
- Truncated JPEG at 40% and 90%: FAIL with the reason, nothing written, source hash recorded.
- PNG contents named `.jpg`, opaque and transparent: delivered as a real JPEG. Transparent areas become the contract background (white), not black, and the product colour is kept.
- 8000×6000 (48 MP) photo stored sideways with EXIF orientation 6: delivered upright at 1600×1200.
- 9100×6800 (62 MP) source: refused with "60 megapixels" in the reason, nothing written.

**Fixture run on this build** (2026-12-19, Windows 11 x64, Native AOT release build driven through UI Automation, contract Fit 1600×1600 / 300 KB / minimum 0). The scripts are in `tests/benchmark/`: `make-delivery-fixture.ps1` makes the files and `drive-and-verify.ps1 -AllowReduction` drives the app. Each PASS file is checked with GDI+ (a different decoder) for dimensions, bytes, no upscaling, aspect ratio, no EXIF orientation tag and upright pixels. `-AllowReduction` accepts a smaller size with the same aspect ratio, because this pipeline shrinks content to meet the byte limit and records it.

| Per 200-file set | Seed 7 | Seed 11 |
|---|---|---|
| PASS outputs that break the contract or the pixel checks | **0** / 185 | **0** / 185 |
| Photos, EXIF-rotated (3/6/8), small, PNG-named-`.jpg`, 31 MP | 145 / 145 | 145 / 145 |
| Truncated JPEGs delivered | **0** / 15 (all FAIL with the reason) | **0** / 15 |
| Noise images delivered | 30 / 30, all reduced (longest side median 1155 px, minimum 1023–1026) | 30 / 30, same |
| Originals changed; files written but not PASS; unnamed controls | 0; 0; 0 | 0; 0; 0 |
| Time, 200 files (app's own count) | 22.4 s | 26.4 s |

The 12-image large set (`-Large`: 34–50 MP, half with EXIF orientation 3, 6 or 8) produced 12 of 12 correct and upright in 4.4 s. Photos reached the 0.98 quality ceiling under 300 KB. The noise images fit at a median quality of about 0.62 after reduction.

**Limits of this run.**
- Self-authored synthetic fixture, one machine.
- The minimum-size rule was 0, so noise could be reduced without limit. With a minimum longest side, those files become FAIL with the measured size instead.
- Truncated PNG, TIFF and GIF sources are not tested.
- The source check rejects a JPEG that its parser does not support (for example arithmetic or lossless coding). Windows imaging cannot decode those either, but a real camera file with stray bytes between segments would also be refused. That is untested on real files.

## Competitor comparison, recorded on an earlier build (2026-12-16)

Recorded on the comparison branch's own build, **not this pipeline**, and not repeated here. Caesium, NConvert and XnConvert are not installed on this machine. Same fixture and seeds, same contract (1600×1600 / 300 KB), checked by the same GDI+ verifier (`tests/benchmark/verify-folder.ps1` for files written by the other tools). `run-nconvert.ps1` is the NConvert harness used.

| Per 200-file set (seed 7 / 11) unless noted | Earlier build | Caesium CLT 1.5.0 | NConvert 7.315 loop (q95→25 until ≤ 300 KB) | NConvert preset q85 | XnConvert 1.118 window (seed 7 only) |
|---|---|---|---|---|---|
| Files delivered that break the contract or are damaged | 0 / 0 | 65 / 64 | 15 / 15 | 45 / 45 | 45 |
| Truncated JPEGs delivered as if fine | 0 | 15 / 15 | 15 / 15 (prints "Corrupt JPEG data", exits with success) | 15 / 15 | 15, no warning shown |
| EXIF-rotated photos delivered sideways | 0 | 30 / 29 (tag stripped, pixels not rotated) | 0 | 0 | 0 |
| PNGs named `.jpg` written as PNG bytes | 0 | 20 / 20 | 0 | 0 | 0 |
| Noise images under 300 KB | 4 / 30 | **30 / 30** | 4 / 30 | 0 / 30 | 0 / 30 (no size-target option) |
| Time, 200 files | 12.4–15.8 s through the UI | 39–45 s | 43–46 s | **10.6–11.5 s** | 16 s |

Other recorded results:
- **Large photos.** Caesium delivered 6 of 12 large photos correctly; the rotated ones were sideways.
- **Transparency** (10 PNGs named `.jpg`, 5 transparent). NConvert turned every transparent background black. This set was hand-made; no script for it is kept. The test above covers the same case for this pipeline.
- **Where incumbents were better.** NConvert matched every deliverable image, and its preset was about 25% faster. Caesium fits more quality into each byte: all 30 noise images at full size, against 4 of 30 for the earlier build.

**How this build compares.** Matching the recorded numbers against this build's run above is a hypothesis, not a measurement. This pipeline delivers the 30 noise images by shrinking their content and recording it, where the earlier build failed them. Whether a shrunk image is acceptable is the user's decision, through the contract's minimum longest side. Setup time with each tool was never measured with users.

## Keyboard-only core task (2026-12-31)

`tests/ui/keyboard-only.ps1` is a test only; the focus fixes ship in the same change. It drives the published exe with real key presses only: the Tab order both ways, typed source and output folders, a batch of 120 synthetic photos started with Enter, a second batch cancelled with Cancel, the Settings flyout, accessible names and the app's own close. The photos are created in a sandbox folder for each run and removed afterwards.

- Control run, before the fixes ([ui-capture run 52907890191](https://github.com/RunLumi/windows-foundry/actions/runs/52907890191), head `3e7f9c6`, GitHub's Windows runner, published x64 exe): six checks failed. No control had keyboard focus at launch. Enter on Convert batch moved focus to Results, the next control: Run was disabled while the batch ran, and a disabled button that has focus loses it. Focus stayed on Results during and after the batch, so the cancel and Settings steps could not start from Convert batch (their failures follow from it). The Tab order, the typed folders, the batch (120 passed, 0 failed, 120 JPEG files and the manifest) and the accessible names passed.
- Fixes ([commit `4c8525f`](https://github.com/RunLumi/windows-foundry/commit/4c8525f)): focus starts on Source folder. Convert batch stays enabled while a batch runs; the guard in `RunClicked` still stops a second batch from starting. If Cancel has focus when the batch ends, focus moves to Convert batch before Cancel is disabled. The control run never reached the Cancel step, so the effect of this last fix on the control is not measured.
- Fixed run ([ui-capture run 52908491828](https://github.com/RunLumi/windows-foundry/actions/runs/52908491828), head `4c8525f`): passed with 0 problems. Launch focus is on Source folder. Tab during the batch reaches Cancel, Cancel ends the batch ("Cancelled. Completed outputs remain and are listed in the manifest."), and focus returns to Convert batch. The usage switch did not take focus in this build, so Tab in the flyout reached the privacy link, and Escape returned focus to Settings. No interactive control or focus stop lacks a name. The focus-loss drill took focus from the app, and the drive restored it. The 120-photo batch took 7.8 s on the runner.
- Installed test package, x64 and ARM64 ([msix-package run 52908928635](https://github.com/RunLumi/windows-foundry/actions/runs/52908928635)): passed on both architectures, with 0 problems in each drive run. The x64 and the ARM64 test packages each installed, launched, stayed responsive, ran the drive, updated in place from 0.1.0.0 to 0.1.1.0, launched again and uninstalled; the package signatures were valid under the test certificate. The ARM64 job ran on a native `windows-11-arm` runner. This is the test flavor only; it is not a Store package.

Not covered: Narrator speech order, 150% and 200% scale, and the Store-signed package. Dark and high contrast: the section below. The cancel step relies on the batch still running when Tab reaches Cancel; it runs about 8 s on the runner, and if a faster machine finished it first, the step would fail rather than pass. The 1.0.0 package does not contain these fixes. 1.0.1, which does, is live: on 2027-01-01 the public catalog listed only 1.0.1.0 packages ([tracker](../../docs/STORE_RELEASE_TRACKER.md)).

## Dark theme and high contrast for the core task (2026-12-31)

`tests/ui/theme-gates.ps1` (new, test only) runs the keyboard-only core task (`keyboard-only.ps1`) in the dark app theme and in Windows' four high contrast schemes, at 100% on a 1920 x 1080 and a 1024 x 768 display: ten gates. Before each gate the theme or scheme is set and checked (a scheme must apply: its window and window text colours equal its theme file's), and afterwards the setting that was found is restored. Each gate checks the three images the drive saves: `launch.png`, `after-batch.png` and `after-cancel.png`. In a high contrast scheme every pixel must be a system colour or a blend of two, and no filled area may be in another colour (`Test-FoundryPalette`; at most 0.5% of pixels may fail either test). In the dark theme the median luminance must be below 0.25. The helpers are the ones Port Doctor's theme gates use (`tools/uitest/FoundryContrast.psm1`).

Runs (GitHub's Windows runner):
- [52971493097](https://github.com/RunLumi/windows-foundry/actions/runs/52971493097), `ui-capture.yml`, published x64 exe, head `a159be5`, before the focus fix below: all ten gates pass. Dark: the median luminance of every image is 0.059, and the app theme reads 0 (dark) before and after both dark gates. High contrast: the scheme applies in all four schemes at both sizes; off-palette pixels are 0.004% to 0.022% (limit 0.5%), and no filled area is off-palette. In every gate the batch reports 120 passed and 0 failed, 120 JPEGs and the manifest are written, Tab during the batch reaches Cancel, and the cancelled batch returns focus to Convert batch.
- [52977231759](https://github.com/RunLumi/windows-foundry/actions/runs/52977231759), `ui-capture.yml`, published x64 exe, head `a3774a0`: all ten gates pass again (drive exit 0 in 380 s). No other process held focus in any gate.

Installed test packages, the same two drives (`msix-package.yml`, test flavor, head `a3774a0`, [52977236040](https://github.com/RunLumi/windows-foundry/actions/runs/52977236040)): on x64, `keyboard-only.ps1` and all ten gates pass, and the Windows App Certification Kit reports PASS overall. On ARM64 both drives pass too. Install, update and uninstall pass on both architectures. On ARM64, two gates recorded a focus loss to another process while the batch ran: WindowsTerminal in High Contrast Black at 1920 x 1080, and `wsl.exe` in High Contrast #1 at 1920 x 1080. Each time the drive brought the app back and the gate passed.

**Found and fixed in this change.** The first installed run ([52973672751](https://github.com/RunLumi/windows-foundry/actions/runs/52973672751), head `a159be5`) failed two of ten ARM64 gates: `wsl.exe` took focus once in the forward Tab order (High Contrast #1, 1920 x 1080) and once while the batch ran (High Contrast Black, 1024 x 768). The keyboard drive recovered such a loss only in its Tab-to-control step, so the other focus reads counted the other window as the app's behaviour. `keyboard-only.ps1` now reads focus through `Get-AppFocus` at every step that depends on it. When another process holds focus, the drive brings the app back with no key sent and lists the loss in `focusLeftApp`, as its header already described. Focus that stays inside the app is still checked, so a focus move by the app itself still fails the step. No app code changed.

**Store package.** Both flavours of commit `a3774a0` were built: the test flavor is run [52977236040](https://github.com/RunLumi/windows-foundry/actions/runs/52977236040) and the store flavor is run [52977240775](https://github.com/RunLumi/windows-foundry/actions/runs/52977240775). `python tools/store_packages.py batch-converter --test-run 52977236040 --store-run 52977240775` prints READY for both `.msixupload` files (x64 4.33 MB, ARM64 4.21 MB; capabilities `internetClient` and `runFullTrust`). The package version is 1.0.1; 1.0.0 was live when it was built. With the owner's authorization, both files were submitted for certification on 2026-12-31 (UTC) as submission `1152921505702907110`. 1.0.1 is live: on 2027-01-01 the public catalog listed only the 1.0.1.0 x64 and ARM64 packages ([tracker](../../docs/STORE_RELEASE_TRACKER.md)). The certification report was not read.

Not verified: Narrator, 150% and 200% scale, the light theme inside each high contrast scheme (not a gate), and the Store-signed package. The off-palette browns are close to the icon's `#875600` (the icon is in the title bar). The yellow title bar is drawn by Windows in the scheme's active-title colour (`ActiveTitle` 245 197 42 in High Contrast Black's theme file).

## Store search text (2027-01-01)

Market: US, English. Primary search: "batch image resize". The live 1.0.1 text never says "resize", so the short description and the description now name the task first. Not live until the next Store submission.

- **Positions, Microsoft's public web search, US, first 80 results, read once on 2027-01-01:** first for the app's own name. Not found for "batch image resize", "bulk image resize", "resize product photos", "image resizer", "compress jpeg", "webp to jpg" or "batch image converter". Search volumes are unknown.
- **Alternatives at the top of "batch image resize":** Batch Image Resize, Image Compressor +, Resize multiple images at once. They were not installed or compared.
- **Why someone would switch (hypothesis):** one batch meets a pixel limit and a KB limit together, and every output is read back and checked.
- **Name:** unchanged. The apps at the top for these searches carry the task in their names. A challenger for the owner to consider is "Batch Photo Resizer for Shops"; its availability was not checked.
- **Keywords:** the list is updated, but Partner Center did not keep keywords on 2026-12-24 ([store-submission](../../docs/agents/store-submission.md)), so the text has to carry the search words.
- **Read again:** two weeks after the new text is live.

## Pending

- Repeat the Caesium, NConvert and XnConvert runs on this pipeline with Fit and Pad contracts. The recorded runs used an earlier build. Neither tool's "exact size" behaviour has been verified, so no superiority claim is made.
- Source integrity checks for PNG, TIFF and GIF, and real camera JPEGs with unusual segment layouts.
- PNG and WebP output; keeping an sRGB ICC profile as a contract option.
- A user-selectable quality floor in the UI (the contract file supports it; the app accepts 0.45 only).
- CMYK and 16-bit sources.
- Real catalog images from users.
- Accessibility pass with Narrator.
- AOT publish of the app; installer and signing.

## Evidence and release gate
See [V2 product brief](../../docs/products/briefs/18-batch-converter.md). This is a bounded working slice, not the full V2 specification. Windows builds, launch, AOT, accessibility, real fixtures, localization, original assets, installer/signing and actual competitive/user evidence must be recorded before promotion. No account, entitlement or release, and no backend beyond anonymous usage statistics (on by default, off in Settings).
