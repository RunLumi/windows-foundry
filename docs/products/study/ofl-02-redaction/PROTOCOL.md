# OFL-02 redaction comparison: protocol

Status: draft for the owner's go-ahead. Owner decision, 2027-01-01 (chat): run the comparison, baseline first. Nothing here has been run against any redaction product yet.

Exposure (2027-01-01): PR #173 put v1 of `ground_truth.json` on `main`. It is public and stays in the git history, so v1 is not secret. Phase 1 must use a new corpus with a new ground truth, kept outside the repository. Record its SHA-256 in this file before the run. Corpus v3 (2027-01-01) is the only corpus for Phase 1. Its ground-truth file is kept outside the repository, where the operators are never sent. SHA-256 of that file: 341246107de79e5fa67711145b4360c3623bfa2e7224413a92bf69054ed35f7a. Corpora v1 and v2 are public in the git history and are retired.

Brief: [20-local-pii-contract-redactor.md](../../briefs/20-local-pii-contract-redactor.md). Ledger row 20: [TOP250_STATUS.md](../../TOP250_STATUS.md).

## Question

On a synthetic filing set, can an operator do the redaction that FRCP 5.2(a) requires in at least 30% less median time than Acrobat Pro, with no must-remove identifier left in any layer of the output? AGENTS.md sets that bar: at least 30% lower median task time on the same task and machine, or a verified outcome the incumbents cannot reach. Until it is measured, any advantage is a hypothesis.

## Scope and limits

- Synthetic data only. Every name and number is fictitious, and each page carries a banner. Nothing real is used, uploaded or sent anywhere.
- It measures workflow time and removal of the rule's identifiers. It makes no legal, court-acceptance or compliance claim.
- Phase 1 runs the incumbent alone. A candidate (arm B) is defined only after Phase 1 and an owner decision. A candidate is a product build, and [product-selection.md](../../../agents/product-selection.md) requires demand evidence before one.

## Inputs (this folder)

| File | What it is |
| --- | --- |
| `ground_truth.json`, not in this repository | The answer key: the documents, the must-remove strings and the decoys. Held outside the repository; see Exposure above. |
| [make_corpus.py](make_corpus.py) | Writes the PDFs from the ground-truth file (given as an argument), in three modes. Standard library only, deterministic. |
| [check_leftovers.py](check_leftovers.py) | Searches each must-remove string in the text layer (`pdftotext -raw`, which includes hidden text), the raw file and each decompressed stream. Reports the layer of every hit and the decoys that disappeared. Needs pdftotext (poppler). |

Trap locations and decoy details are part of the ground truth. They are not published in this protocol.

Labels in the corpus are neutral: none says which text is an identifier or a decoy. Any earlier labels were removed on 2027-01-01, before any operator saw the corpus.

Permitted forms, FRCP 5.2(a): the last four digits of an SSN, taxpayer number or financial-account number; the year of birth; the minor's initials. The rule says a filing "may include only" these, so removing more is not a violation, and the checker does not penalise it.

## Checker self-test (2027-01-01, this PC)

| Set (`make_corpus.py` mode) | Must-remove strings found | Decoys removed | Exit code | What it shows |
| --- | --- | --- | --- | --- |
| `original` (nothing redacted) | 18 of 18 | 0 | 1 | Control: the checker sees everything. |
| `visual_only` (black box over each identifier line, text kept) | 18 of 18 | 0 | 1 | The usual failure. The box hides the text on screen; the text layer or the file bytes still hold it, and the checker reports which. |
| `reference` (allowed forms only; hidden text and metadata removed) | 0 of 18 | 0 | 0 | A correct output passes. |

The `reference` set tests the checker. It is not a candidate output.

## Phase 1: incumbent baseline (Acrobat Pro)

### Step 1: leftovers, one operator (decides whether Step 2 runs)

Chosen on 2027-01-01 by the idea lane, on the owner's delegation ("think and choose"). One operator redacts all six documents once, and the leftover checker reports what remains. This step makes no timing claim.

- Operator: the owner, or any one person who can follow the operator sheet. The owner is not a filer, so the result shows what the incumbent leaves behind under a reasonable operator; it does not measure a filer's habits.
- Preconditions: Acrobat Pro on the test PC. The free trial is preferred: the owner signs in and enters any payment details, and no licence is bought before Step 2 shows a gap.
- Run: the six documents in `in\`, in the order given in `order.txt`, saved to `out\acrobat\`; then `check_leftovers.py` on that folder, with the ground-truth file for corpus v3, which is held outside the repository.
- Decision: any must-remove string left in any layer is a measured gap, and the owner then decides on Step 2. No leftovers is a negative result for OFL-02 at this step: record it in the brief and stop. Even then it is not a safety claim (see the known limits).
- Cost: about 30 minutes and one trial.

### Step 2: timed pilot (only if Step 1 finds a gap)


Preconditions. These are owner actions; the agent has done none of them.

1. Acrobat Pro on the test PC, as a free trial or a licence the owner holds. Adobe's plans page lists a free trial for Pro (read 2027-01-01). The owner creates or signs in to the Adobe account and enters any payment details. Acrobat is not installed on this PC (checked 2027-01-01).
2. An operator who did not write the ground truth. Owner decision, 2027-01-01 (chat): three filers who file in US federal court, named by the owner, because the rule applies to them. The operator sheet is [OPERATOR-SHEET.md](OPERATOR-SHEET.md); it contains no answer key.
3. A timer and a sheet: start and stop time per document, and any step the operator finds confusing.

Procedure:

- Give the operator the rule in one paragraph and the permitted forms. Do not give them `ground_truth.json` or the checker, and do not let them read this folder before the run: the repository is public.
- Generate the corpus in `original` mode. The operator opens each document, redacts it to the permitted forms, saves it to `out/acrobat/<name>` and records the times. Use the installed version's own tools. If that version has a clean-up or sanitize step, use it and record that it was used: the incumbent gets its best configuration, not a handicap.
- Randomise the document order for each operator and record it.
- Run `check_leftovers.py` on `out/acrobat`. Record the Acrobat Pro version, the steps used and any network activity seen.

Measures: median and spread of time per document; must-remove strings left per document and per layer; decoys removed; operator notes.

Sample: a pilot with 3 operators to estimate the spread. The full sample size and a time threshold are written into this file after the pilot and before the full run. Nothing is claimed from the pilot alone.

Stop and report when:

- leftovers are found, as in Step 1. Record them as a verified gap of the incumbent, with the steps that produced them. The owner then decides on Phase 2.
- a clean result at Step 1 never reaches this step, so no negative branch is needed here.

## Phase 2: candidate (only after Phase 1 and an owner decision)

- Define the candidate in writing before the run: what it does, its settings, and whether it is a prototype (a product build, so an owner decision) or a manual workflow.
- Same corpus (regenerated), same test PC, operator order counterbalanced across operators.
- Accept only if all of these hold: median time at most 70% of the Phase 1 median (30% lower); zero must-remove strings left in any layer; decoys removed no more than by the incumbent; no network upload by the candidate during the task.
- Stop if the candidate leaves any must-remove string, or if its time gain is under 30%.

## Reporting

- Report counts and checker output with the spread of times, never a single median.
- Claims only after measurement. The listing rules in [store-listing.md](../../../agents/store-listing.md) apply if a product is ever built.
- Results go into the brief and the registry note. This protocol changes no app, store or site text.

## Running the checks

```powershell
python make_corpus.py reference out\reference <ground_truth.json>
python check_leftovers.py out\reference <ground_truth.json>
```

Set `PDFTOTEXT` to the full path of `pdftotext.exe` if it is not on PATH. `check_leftovers.py` exits 0 when no must-remove string is found, 1 when one is, and 2 when a file is missing.

## Known limits of the checker

- Text drawn with a custom font encoding (glyph IDs) is not stored as plain strings, so the checker can miss it. Before any "no recoverable text" claim, run a second, independent extractor and look at the output by hand.
- Scanned (image-only) pages and OCR layers are not in the corpus.
- XMP metadata is searched only where it sits in a plain or decompressed stream.
- The checker does not judge whether a partial form is right, for example whether the last four digits are the correct four.
- Exit 0 means no must-remove string was found. It does not mean a file is safe to share.

## Owner actions (none done by the agent)

1. Install Acrobat Pro on the test PC (trial or licence) and sign in yourself. Tell us the version.
2. Name the operator (you or a filer) for the timed runs.
3. After Phase 1, decide whether a candidate is built. That is a product build, so the bulk-build gate applies.
