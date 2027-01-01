# 20. Local PII & Contract Redactor (intake OFL-02)

State: `new candidate: needs demand research` (ledger rank 20, [TOP250_STATUS](../TOP250_STATUS.md)). Demand unknown. No app, scaffold, competitive spec or build exists, and none is proposed here. Created 2027-01-01 by the idea workstream (08:11 run): evidence only, no app code changed.

Intake: [ideas/registry.json](../../../ideas/registry.json) OFL-02, from the founder's list (the registry's source note dates the capture to 2026-12-17; `source_order` 2). Platforms: Windows and macOS.

De-duplication, checked 2027-01-01:
- `apps/` (20 apps) has no PDF redaction app. Their "redact" matches are screen-capture, bug-report, credential and fixture redaction.
- `docs/products/competitive-specs.json` and `first-20.json` have no PDF redaction product. Their "redact" matches are the same non-PDF jobs (screen-clip, dev-proxy, macro-recorder).
- [top-250.csv](../../../ideas/top-250.csv): the nearest rows are rank 42, "Disclosure file index" (legal assistants; a searchable manifest with exception notes; apps/file-organizer overlap), and rank 50, "Support bundle privacy review" (preview personal data before sharing diagnostic files; apps/screen-clip overlap). Neither is a redaction job.
- Overlap recorded, not a duplicate: [OFL-09](../../../ideas/registry.json) (No-Subscription Operational PDF Workbench) lists "redact" among the operations of a broader PDF workbench for small legal offices. A redaction mode there would overlap this job. Mac Foundry's `pdf-redaction` opportunity, which OFL-09 cites, is outside this repository and was not read.
- Not previously rejected. No new idea was searched or logged in this run.

## Target customer
The registry's buyer: small legal, finance and consulting teams sharing sensitive PDFs. This is a hypothesis; no interviews or observations are recorded. The narrowest concrete segment is people who file in US federal court, because the filing rule is explicit (see below). Finance and consulting demand is not sized.

## Demand evidence (dated)

### The recurring obligation (verified)
- Federal Rule of Civil Procedure 5.2(a), read 2027-01-01 at [LII](https://www.law.cornell.edu/rules/frcp/rule_5.2): unless the court orders otherwise, a filing that contains a social-security number, taxpayer-identification number, birth date, a minor's name or a financial-account number may include only the last four digits of the SSN or taxpayer number, the year of birth, the minor's initials and the last four digits of the account number.
- The same text: it applies to each electronic or paper filing. Exemptions (5.2(b)) include administrative and state-court records and certain pro se habeas and 28 U.S.C. §2255 filings. A filing may be made under seal, with a redacted public copy (5.2(d) and (f)). A court may require more redaction by protective order (5.2(e)). A sealed reference list may accompany a redacted filing (5.2(g)).
- Not read: criminal, bankruptcy and state-court rules, and local district rules, which a search summary says can add duties. The Federal Judicial Center review that summary cites was not opened.
- How often: per filing that carries these identifiers. No source measures how many filings per firm per month do. Unknown.
- Federal civil caseload totals: not retrieved. uscourts.gov statistics pages were found by search but not read. Unknown.

### Who does the work (secondary, unverified)
- US lawyers: about 1.37 million in 2025 and 1.35 million in 2024, per the ABA's 2025 Profile as summarized in a search result. The ABA's own pages could not be read on 2027-01-01: americanbar.org showed a site-outage notice (last updated 2026-12-28).
- About three-quarters of US lawyers practise privately, and small firms hold most of them, per an undated Above the Law item that cites ABA figures (search result; the exact post was not confirmed and was not opened).
- Arithmetic (estimate): 1.37M × 0.75 ≈ 1.03M private-practice lawyers.
- Share who file in court or send documents with these identifiers: unknown. For sizing only, assume 10% to 30%, which gives about 100,000 to 310,000 relevant lawyers. This assumption is not sourced.
- Finance and consulting teams: not sized.

### Search and store signals (dated readings)
Method: the built-in browser on public Microsoft Store search pages, with no sign-in. The text reader returned no result text, so the cards were read from 0.6-scale screenshots. Star averages are shown on the cards; rating counts were not read. Ratings are not installs.

| Read | Query (market) | What was seen in the first viewport |
| --- | --- | --- |
| 2027-01-01 | "redact pdf" (en-US) | PDF X: PDF Editor & PDF Reader (Free, 4.5); PDF Reader - View and Edit PDF, KDAN (Free, 4.7); iLovePDF: PDF Reader and Edit (Free, 4.8); Mozilla Firefox (Free, 4.2). No card names redaction. |
| 2027-01-01 | "pdf redaction" (en-US) | PDF X (4.5); Adobe Acrobat Reader DC (Free, 3.3); Mozilla Firefox (4.2); KDAN PDF Reader (4.7). No card names redaction. |

Reading: the first viewport of both queries shows general PDF readers and a browser. That is a supply signal (no redaction-specific app appears first), not demand. Search volume for these phrases was not retrieved, because no keyword tool was read, and the Store publishes no impressions or installs.

## Incumbents (verified where marked)
- **Adobe Acrobat Pro**, verified on Adobe's plans page read 2027-01-01 ([adobe.com/acrobat/plans.html](https://www.adobe.com/acrobat/plans.html)): US$19.99/mo on an annual plan billed monthly, shown with "incl. VAT" as displayed. The page says cancelling after 14 days costs half the remaining annual commitment. Its feature table lists "Redact sensitive information" as a primary feature. Acrobat Standard (US$14.99/mo) does not include it. Acrobat Studio (US$24.99/mo, "includes everything in Acrobat Pro" plus AI Assistant) does. Not checked: whether Pro's redaction detects personal identifiers automatically, and whether it needs a network connection.
- **PDF X** (Store, 4.5): "trusted by over 30 million users" is the card's own claim, not verified. Redaction not checked.
- **KDAN PDF Reader** (Store, 4.7) and **iLovePDF** (Store, 4.8): the cards describe reading and editing. Features and where files are processed were not read.
- Free or one-time alternatives with redaction: not checked.

## Offline value (evidence update)
- The rule requires redaction. It does not say where the work is done.
- ABA Formal Opinion 477R (May 2017), as summarized in search results; the ABA pages were unavailable on 2027-01-01. The summaries say lawyers must make reasonable efforts to protect client information, which includes knowing where data is stored and vetting vendors. That is not the opinion's text. It asks for reasonable care, not local-only processing, so a local workflow is a reasonable option to evaluate, not a requirement.
- Adobe Acrobat Pro already offers redaction in a desktop app. The registry's offline claim alone does not differentiate against it. Any advantage would have to come from the steps around redaction: reviewing detected identifiers and verifying the output. Both are hypotheses.
- Verification risk: the title of a PoPETs 2023 paper, "Story Beyond the Eye: Glyph Positions Break PDF Text Redaction" (Maxwell Bland, Anushya Iyer, Kirill Levchenko; [PoPETs 2023](https://petsymposium.org/popets/2023/popets-2023-0069.pdf)), indicates that covering text is not enough and the output needs checking. The title and authors come from metadata in a model-extracted summary; the paper itself was not read. A count of name redactions from an earlier search summary is unverified.

## Leads not read (no claim made)
- A government examination of Adobe Acrobat Pro DC's redaction, dated October 2021 by its file name: https://www.cyber.gov.au/sites/default/files/2023-03/PROTECT%20-%20An%20Examination%20of%20the%20Redaction%20Functionality%20of%20Adobe%20Acrobat%20Pro%20DC%202017%20%28October%202021%29.pdf. It returned HTTP 403 on 2027-01-01. Read it by another route before any redaction claim.
- News on redaction mishaps (an October 2025 IT Brew article): HTTP 403 in the browser; search summary only.

## Unknown
- Search volume and impressions for these phrases, installs and MAU: not public.
- Filings or productions per firm per month that carry these identifiers, and how many reviewers check each redaction.
- Whether Acrobat Pro detects identifiers automatically, and whether it runs fully offline.
- Whether PDF X, KDAN PDF Reader or iLovePDF redact, and where they process files.
- Federal civil caseload totals; state and local rules.
- Finance and consulting demand.
- The ABA 2025 figures and the small-firm share (secondary only).

## MAU reasoning (hypothesis)
Same convention as OFL-11, for comparability: MAU ≈ 1.5 × monthly installs (30% of an install cohort active the next month, 20% two months later, nobody after; both figures unsourced).

| Step | Figure |
| --- | --- |
| Relevant lawyers (estimate, see above) | about 100,000 to 310,000 |
| 1,000 MAU | about 667 installs a month, about 8,000 a year |
| Share of the relevant base that must install each year | about 3% to 8% |
| Relevant Store impressions a month at an unsourced 5% install rate | about 13,300 |

The audience is not obviously too small, but the arithmetic needs 3% to 8% of relevant lawyers to install each year, and no conversion data exists. The price hypothesis is $29 a month or $199 lifetime for a team licence. Acrobat Pro lists US$19.99 a month for one user and already includes redaction, so a team price needs its own comparison, which the evidence here cannot make.

## Demand verdict (2027-01-01)
Demand unknown. The filing obligation is explicit and recurs with each filing (verified). Incumbents already include redaction at a published price (verified). The two Store queries show no redaction-specific app in the first viewport: at most a discovery gap, not demand. Offline value is not a differentiator on its own. The state stays `new candidate: needs demand research`.

## Next test and stop condition
- Registry next_test, unchanged: test detection and irreversible removal on a labeled synthetic corpus, then observe professionals handling false positives and output review. This needs people and a legal-professional reviewer, so it waits for the owner.
- For comparison with the AGENTS.md bar: run the same synthetic filing set through Acrobat Pro's redaction and through the candidate, and measure median task time, missed identifiers and recoverable text after redaction. Acrobat Pro needs a trial or licence, which is an owner action. No account was created and nothing was signed in here.
- Stop condition, from the registry, unchanged: stop if redactions cannot be verified independently, or if users need legal or compliance claims the app cannot support. Added here: stop if the measured time gain over Acrobat Pro on the same task is under 30%.
- Unattended steps left: read the cyber.gov.au report by another route, and the ABA pages when the site returns. Nothing else here can be done without a person.

## Comparison (owner decision, 2027-01-01)
- Owner decision in chat, 2027-01-01: run the comparison, baseline first (Acrobat Pro alone on a synthetic filing set). A candidate is considered only after the baseline. The protocol and checker are in [docs/products/study/ofl-02-redaction/PROTOCOL.md](../study/ofl-02-redaction/PROTOCOL.md).
- Prepared on the 09:03 run: the synthetic corpus generator and ground truth (six documents, 18 must-remove strings, 17 decoys) and the leftover checker. Self-test on this PC: the unredacted and visual-only sets are caught (18 of 18 strings left, exit 1); the reference set passes (exit 0).
- Not run: Acrobat Pro is not installed on this PC (checked 2027-01-01); no operator is named; no candidate exists. The protocol lists each as an owner action or owner decision.

## Owner decisions
1. Decided 2027-01-01 (chat): run the comparison, baseline first. Chosen on the owner's delegation: Step 1 is one operator with the Acrobat Pro free trial, and three filers are needed only if Step 1 finds a gap (protocol). Still open: install the trial and run Step 1, and decide on a candidate after the baseline.
2. Whether the registry's $29-a-month team price is tested at all, given Acrobat Pro's published US$19.99 a month for one user.
