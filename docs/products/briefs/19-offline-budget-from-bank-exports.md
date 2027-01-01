# 19. Offline Budget from Bank Exports (intake OFL-11)

State: `new candidate: needs demand research` (ledger rank 19, [TOP250_STATUS](../TOP250_STATUS.md)). Demand unknown. No app, scaffold, competitive spec or build exists, and none is proposed here. Updated 2027-01-01 by the idea workstream (00:11 and 04:11 runs): evidence only, no app code changed.

Intake: [ideas/registry.json](../../../ideas/registry.json) OFL-11, logged 2026-12-19 ([WORKLOG 2026-12-19 15:14](../../../ideas/WORKLOG.md) has its MAU reasoning). Earlier Store readings: [WORKLOG 2026-12-26 08:19](../../../ideas/WORKLOG.md) (PR #124). De-duplication, re-checked 2027-01-01: `apps/` (20 apps), `competitive-specs.json`, `first-20.json` and `top-250.csv` have no household budgeting product. The "budget" matches there are a power budget, a model resource budget, and bookkeeper or finance-analyst rows (WIN-BANK-*, WIN-OFFICE-02, WIN-OFFICE-06), which have a different buyer and job.

## Target customer
Households who budget monthly on a Windows PC and who do not want to give bank logins to an aggregator or pay for a budgeting subscription. This is the registry's buyer. It is a hypothesis; no interviews or observations are recorded.

## Demand evidence (dated)

### Who budgets
- 74% of more than 2,000 US adults have a monthly budget: NerdWallet's 2023 Harris Poll, fielded 2023-03-31 to 2023-04-04 ([NerdWallet](https://www.nerdwallet.com/article/finance/data-2023-budgeting-report); search summary, page not opened).
- 25% of Americans still lack a monthly budget: [Fortune, January 2025](https://fortune.com/article/how-to-budget) (search summary; the excerpt does not name the survey).
- 53% follow a monthly budget in 2026, up from 47% in 2021: Ramsey Solutions' State of Personal Finance survey, as reported in a search summary. No Ramsey page was opened or retrieved, so this is a low-case bound only.
- More than 1 in 5 of 2,040 US consumers use their bank's budgeting app: [PYMNTS, May 2025](https://www.pymnts.com/report/study/consumers-say-they-want-budgeting-tools-but-arent-using-them/) (search summary).
- Budget reviewed in a 30-day window (mid-February to mid-March): 29% in one Bankrate reading (year not stated in the excerpt) and 34% in the reading cited by [CPA Practice Advisor, 2025-06-10](https://www.cpapracticeadvisor.com/?p=162791). The two differ; treat as 29 to 34%.

How often: a monthly import and reconciliation, with occasional checks (registry). No source measures how often budgeters import bank exports. Unknown.

### Windows share
- Windows is 64.4% of US desktop OS usage in November 2026 (OS X 19.39%, macOS 7.09%, Linux 4.96%, Chrome OS 4.15%): [StatCounter, United States desktop](https://gs.statcounter.com/os-market-share/desktop/united-states-of-america), page read 2027-01-01. This is usage share, not a count of PCs or households.

### Population base (estimate)
- US population on 1 July 2025: 341,784,857 (Census Bureau, Vintage 2025). Source: a Hawaii state copy of the Census table, [NST-EST2025-POP.pdf](https://files.hawaii.gov/dbedt/census/popestimate/2025/state-pop/NST-EST2025-POP.pdf) (search summary, not opened). census.gov returned HTTP 403 to the built-in browser on 2027-01-01.
- Adult share: not read nationally. Assumed 78%, from Ohio's 78.7% in the same table family. Estimate.

### Arithmetic (hypothesis)
| Step | Figure |
| --- | --- |
| US adults: 0.78 × 341.8M | about 267M |
| Monthly budgeters: 0.53 (low) and 0.74 (high) | about 141M and 198M |
| Windows-PC proxy: × 0.644 | about 91M and 127M |
| 1,000 MAU as a share of the low case | 1,000 ÷ 91M, about 0.001% |

The audience is not the constraint. Reaching and converting it is.

Funnel threshold (hypothesis). Assumptions: 30% of an install cohort is active the next month (the registry's figure, unsourced); 20% two months after install (this brief's assumption); nobody later (conservative). Then MAU is about 1.5 times the monthly installs. For 1,000 MAU that is about 667 installs a month. At the registry's 5% install rate (unsourced), it needs about 13,300 relevant Store impressions a month. The registry's 20,000 impressions a month would give about 1,000 installs and about 1,500 MAU under this curve. Store impressions are not public, so this stays unknown.

## Store signals (dated readings)
Method: built-in browser, no sign-in, optional cookies rejected. Ratings are the figure shown on the card or detail page. Ratings are not installs.

| Read | Query (market) | What was seen |
| --- | --- | --- |
| 2026-12-26 | "budget" (en-US) | First 40 results read as text; 15 are in Personal finance. MoneyPoint 4.6 (3.37K ratings), Money Manager Calendar 4.4 (668), MoneyBook 4.4 (202), Money Pro 4.0 (170), Money Tracker Infinite 4.5 (57), Actual Budget 5.0 (26). |
| 2026-12-26 | "offline budget app" (en-US) | First result UnoFin: Offline Budget & Expense Tracker. No rating captured. |
| 2026-12-26 | "budget" (de-DE) | 27 of 40 in Meine Finanzen. finanzblick 4.5 (844); Mein Haushaltsbuch Pro 5 4.8. |
| 2027-01-01 | "budget" (en-US) | First viewport, read from screenshots (the text reader returned no result text): Actual Budget 5.0 (Free), Money Manager Calendar 4.4, MoneyPoint 4.6, MoneyBook 4.4. The star averages match 2026-12-26. |
| 2027-01-01 | "offline budget app" (en-US) | First viewport: Bible - Multi Version, Amazon Kindle: Reading App, EZ APK App Installer, Microsoft PowerToys. No budget app is visible, and UnoFin is not in the first viewport. |
| 2027-01-01 | "UnoFin" (en-US) | UnoFin: Offline Budget & Expense Tracker, Free, Personal finance. The card says "100% offline & private" and shows local SQLite storage and a 50/30/20 budget planner. No rating on the card. |
| 2027-01-01 | "budget" (de-DE) | First viewport, behind a locale prompt: MoneyBook, Actual Budget (Kostenlos, Meine Finanzen), BudgetBuch (Kostenlos, Meine Finanzen). |

Reading the table: the two readings of "budget" agree. The two readings of "offline budget app" do not. The 2027-01-01 reading shows only the first viewport, and the 2026-12-26 reading covered 40 result links, so they are not comparable beyond that viewport. The cause of the difference is not established. The Store search signal for the registry's primary phrase is therefore unstable.

## Product pages (2027-01-01, the unattended step)

Method: the built-in browser, public pages only, with no install and no sign-in. Actual Budget's homepage and documentation were read as text. The Store pages returned no text to the reader, so the Store details were read from screenshots, with the features list expanded. Store text is the publisher's own claim; none of it was tested in the app.

| Question | Actual Budget (Store listing published by "Actual") | UnoFin (Store listing published by Azor Global) |
| --- | --- | --- |
| Bank files in (CSV, QIF, OFX, QFX, CAMT) | Yes. The homepage and the [importing guide](https://actualbudget.org/docs/transactions/importing/) list these five formats and recommend OFX or QFX. | Not claimed. The Store text describes adding transactions by hand. Its exports are PDF, CSV and JSON. |
| Rules that categorize | Yes. The [rules guide](https://actualbudget.org/docs/budgeting/rules/) runs rules on each imported transaction, matching on payee, amount, account and other fields, and sets payee, category, notes and more. It also creates rules from the user's own categorizing. | Not claimed for imports. It has custom categories and an automatic 50/30/20 split of income and spending. |
| Reconciliation to the statement balance | Yes. The [reconciliation guide](https://actualbudget.org/docs/accounts/reconciliation/) compares the bank statement balance with the cleared total, marks transactions cleared and locks them. | Not claimed. |
| Bank connection through an aggregator | Optional. The [bank sync guide](https://actualbudget.org/docs/advanced/bank-sync/) names five providers, needs the actual-server, and keeps the bank keys on that server. One provider (GoCardless) is no longer accepting new accounts. File import needs no provider. | None. The Store text says no cloud or account is needed, and it contrasts the app with services that require bank logins. |
| Standalone and offline | Yes. The homepage says it runs on the user's own computer, with no account and no subscription. The desktop app keeps its budget on one device and does not sync with others on its own; it can also run a sync server. | Yes. The Store text describes local SQLite storage with no cloud or account. |
| Price, licence, source | Free. MIT licence, public source at [github.com/actualbudget/actual](https://github.com/actualbudget/actual). Read through the GitHub API on 2027-01-01: 31,153 stars, last push 2026-12-31. | Free. Initial Windows release, Store release date 2026-12-03. No public source or licence found. |
| Store signal (en-US) | 5.0 with 26 ratings; Store release date 2024-08-07; about 448 MB. Its "What's new" links to the project's release notes on actualbudget.org. | No rating figure captured (the ratings section was not read in full). |
| Vendor's user claim | The homepage says more than 140,000 people use it. Not verified. | Not stated. |

Store ratings are not installs, so the 26 Store ratings and the vendor's user claim cannot be compared.

Verdict (2027-01-01): Actual Budget documents all three parts of the registry's core job (bank-file import, rules that categorize, reconciliation) in a free, MIT-licensed desktop app that runs standalone. UnoFin's Store text, read on the same day, claims none of the three, so it does not answer the core job; it competes on local storage, a planner and an on-device assistant. The registry's differentiator, offline monthly import of bank exports with reusable local rules and reconciliation, is therefore already available free on Windows, at the level of documented features. A new product would need a measured advantage over Actual Budget on the same import-and-reconcile task (AGENTS.md sets the bar at 30% lower median task time), or a job Actual does not cover. Neither can be shown from a product page; both need people (owner decision 1).

## Incumbents (strongest visible)
- **Actual Budget** (Store, free; 5.0 with 26 en-US ratings on 2026-12-26). Its card reads "a fast, privacy-focused finance app based on the Envelope Budgeting method". The open-source project, [github.com/actualbudget/actual](https://github.com/actualbudget/actual), is MIT-licensed ([Gitpedia](https://gitpedia.pages.dev/wiki/actualbudget/actual), snapshot 2026-05-31). Stars: about 28.3k on the repo page (undated snapshot); 25.9k on 2026-04-16 ([Star History](https://star-history.com/actualbudget/actual)); about 26.7k on 2026-05-31 (Gitpedia); 22.8k on 2026-05-31 (ecosyste.ms); 31,153 on 2027-01-01 (GitHub API, last push 2026-12-31). The Store listing (publisher "Actual", read 2027-01-01) links its release notes to actualbudget.org, so it is very likely the same project; the Store build is not compared with the source.
- **UnoFin: Offline Budget & Expense Tracker** (Store, free; published by Azor Global; Store release date 2026-12-03, read 2027-01-01). Its Store page claims local storage that works offline and a 50/30/20 planner. It does not claim bank-file import, rules or reconciliation (see Product pages). No rating count captured. The strongest direct competitor on the offline claim, but not on the import core.
- **MoneyPoint** (4.6, 3.37K en-US ratings), **Money Manager Calendar** (4.4, 668), **MoneyBook** (4.4, 202), **Money Tracker Infinite** (4.5, 57), **Emjysoft Personal Finance** (3.7 on the 2027-01-01 card; "manage your bank accounts and your family budget"). All free.
- **YNAB**: about $109 a year, from secondary sources checked on 2026-12-19 (ynab.com not loaded). Not re-checked.
- **Mint** (free, shut down): access ended 2024-03-23 per [NerdWallet](https://www.nerdwallet.com/article/finance/mint-app-closing-what-it-means-how-to-pick-a-new-budget-service?lv=true), or 2024-03-24 per [Engadget](https://www.engadget.com/intuit-is-closing-down-mint-its-popular-free-budget-tracking-app-054145229.html), which cites an Intuit spokesperson. The dates differ by one day. Credit Karma kept spending and net-worth tracking but dropped monthly budgets and custom categories (search summary of Mint-closure coverage, pages not opened). The 3.6M 2021 MAU figure is from the 2026-12-19 entry and was not re-read.
- **Microsoft Money in Excel** stopped connecting accounts on 2023-06-30 ([Microsoft FAQ](https://support.microsoft.com/en-us/excel/end-of-support-for-money-in-excel-faq), checked 2026-12-19).

## Offline value (evidence update)
- The shutdown obstacle is dated and real: Money in Excel (2023) and Mint (2024). A local file the user owns survives a shutdown like that.
- The offline claim is already in use. UnoFin's card says "100% offline & private", and Actual Budget says "privacy-focused". So "offline" alone is not a differentiator. The registry's core job is the monthly import of bank and card exports (CSV, OFX/QFX), reusable local categorization rules and reconciliation to statement balances. The 2027-01-01 product-page check (see Product pages) found that Actual Budget documents that workflow and that UnoFin does not claim it.

## Unknown
- Store impressions, installs and MAU for any query: not public.
- Ratings-to-installs ratio: not public.
- Export formats by bank and country: not researched this run (the registry names this as a risk).
- Whether the Store build of Actual Budget is compiled from the open-source project's source (the listing links to its release notes; the build is not checked).
- Whether MoneyPoint or Emjysoft do bank-export import or reconciliation (not checked). UnoFin's Store page does not claim either (read 2027-01-01).
- Whether the 78% adult share is right nationally.

## Demand verdict (2027-01-01)
Demand unknown. Surveys show a large budgeting audience and some bank-app use. Several free budget apps have visible rating counts. Two free privacy-first competitors (Actual Budget and UnoFin) already market the local angle, and Actual Budget also documents the import, rules and reconciliation core (2027-01-01). No source shows Windows installs, impressions or MAU for a product like this. Survey audiences and Store presence are not demand evidence under the build loop's rule that a chart rank or an autocomplete suggestion alone does not establish demand. A new product would have to beat Actual Budget on a measured task, not on a feature list (see Product pages). The state stays `new candidate: needs demand research`.

## Next test and stop condition
- Registry next_test, unchanged: five people import real-shaped synthetic exports from different banks and categorize them with reusable rules. This needs people. Protocol, frozen 2027-01-01: [PROTOCOL.md](../study/ofl-11-budget-import/PROTOCOL.md), with Actual Budget as the baseline. On hold until five participants are found.
- Unattended step: done on 2027-01-01 (04:11 run). The product pages were read; see Product pages. No further unattended step is listed in this brief.
- Stop condition, from the registry, unchanged: stop if Store search shows no reachable impression path to more than 1,000 MAU, or if testers will not repeat the monthly import in under 10 minutes of review. The first half cannot be decided from public data. On the 2027-01-01 reading, the registry's primary phrase returns non-budget apps, which is a weak sign.

## Owner decisions
1. Whether the five-person import test runs, or OFL-11 is held. Decided 2027-01-01 by the owner, in chat: run the test later, with the kit prepared now and Actual Budget as the baseline. Participants are not yet recruited. The earlier recommendation to hold OFL-11 applies only if the test does not run. Protocol: [PROTOCOL.md](../study/ofl-11-budget-import/PROTOCOL.md).
2. Whether the build workstream should keep this row behind ranks 1 to 18, which it does by rank order.
