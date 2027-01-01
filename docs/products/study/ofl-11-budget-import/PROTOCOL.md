# OFL-11 import study: baseline protocol

**Status: frozen 2027-01-01; on hold.** No participant has been recruited, no session has been run, and no result exists. This protocol measures a **baseline in Actual Budget**. It does not test OFL-11, which has no code.

It follows [USER_STUDY_KIT.md](../../USER_STUDY_KIT.md) for consent, participant codes, no coaching, and the rule that five participants are discovery, not proof. The question comes from [brief 19](../../briefs/19-offline-budget-from-bank-exports.md) and the registry's next test for OFL-11.

## Question

Can people import bank exports from several banks and categorize them with reusable rules, in a time that would repeat every month? The registry's next test asks this with five people. This study first measures how long the same job takes in Actual Budget, the best free documented alternative (brief 19, product pages read 2027-01-01).

## Why a baseline first

AGENTS.md says a new product must be at least 30% lower in median task time than the best free alternative, on the same task and the same machine. The baseline must be measured first, with the same files, the same task card and the same kind of PC.

## Design

- **Tool:** Actual Budget, from the Microsoft Store listing published by "Actual" ([apps.microsoft.com/detail/9p2hmlhsdbrm](https://apps.microsoft.com/detail/9p2hmlhsdbrm)) or from [actualbudget.org/download](https://actualbudget.org/download). Record the app version and the Windows version. Use one source for every participant.
- **Participants:** five adults who budget monthly and use Windows, none of them involved in building a Foundry app. Codes P01 to P05. No names are recorded.
- **Data:** five synthetic bank exports for December 2026, in five layouts. Every merchant, name and amount is fictional. The exports and the scoring key are held back until the sessions are over (see Frozen data).
- **Task:** the task card below. The clock runs from the first Import press to the last Lock transactions press. Cap: 45 minutes.
- **Order:** one tool, so no counterbalancing yet. A later comparison with a product uses the same files and PC type, and counterbalances the order as USER_STUDY_KIT.md describes.
- **Stopwatch:** the facilitator may use [time-task.ps1](../time-task.ps1), the repository's stopwatch, and copies the seconds into `minutes_total_timed`.

## Measures

| Measure | How it is recorded |
| --- | --- |
| Total time (primary) | Minutes from the first Import press to the last Lock transactions press |
| Review time | Categorize, transfers and reconcile minutes together. The registry's stop condition uses this measure. |
| Correctness | Every transaction is present, with counts checked per account. Each locked balance matches the statement closing. Transfers are linked. The scoring key lists the specific checks. |
| Manual categories | Transactions the participant set by hand, per file. Automatic categories count as zero. |
| Would repeat | Yes, no or not sure, asked after the task |
| Errors | Import messages and file edits, written down before any workaround |

Scoring: the median of the five total times (the third value when sorted). Report all five values and the range. Report losses and errors as they happen.

## Decision rules

- **Registry stop condition:** stop if testers will not repeat the monthly import in under 10 minutes of review.
- **Proposed for this study** (not in the registry; the owner confirms it before the first session): a median review time of 10 minutes or more is a stop signal, and so is a majority of participants saying they would not repeat the import.
- Five participants count as **discovery, not proof**.

## Session (about 45 minutes per participant)

1. Read the consent text aloud and ask for a yes.
2. Setup, not timed: install Actual Budget if needed, create the budget "Test budget", and create the five accounts and the categories from the task card.
3. Read the task card. The participant says "start", and the clock starts at the first Import press. Give no coaching. If asked, say "do what you would normally do".
4. Stop at the last lock, or at 45 minutes. Record where the participant stopped.
5. Fill in one row of the results template, with codes only.
6. Ask the two questions on the card. The participant deletes "Test budget" afterwards.

**Consent text (read aloud):**

> We are testing a bank-statement tool, not you. You will import five made-up statements and sort the transactions in them. We record how long each step takes, how the app looks at the end, and any comment you choose to give. No names and no real bank data. You can stop at any time without giving a reason. Is that OK?

## Task card (read to the participant)

**Setup (not timed).** Create a new budget called "Test budget". Create five accounts with these names and opening balances on 1 December 2026. Choose the closest account type for each.

| File | Account name | Opening balance |
| --- | --- | --- |
| A | Main checking | 1,840.25 |
| B | Joint current account | 2,310.75 |
| C | Bills account | 512.40 |
| D | Credit card | -612.30 (owed: enter the minus sign) |
| E | Savings | 9,450.00 |

Create these categories, in any group: Income, Other income, Housing, Groceries, Dining, Transport, Utilities, Subscriptions, Health, Shopping, Cash, Fees, Insurance, Interest, Transfers.

**Timed task.** Start the timer when you press **Import** on account A. Stop it when the last account is locked.

1. **Import** each file into its account: A into Main checking, B into Joint current account, C into Bills account, D into Credit card, E into Savings. Set the import fields to match each file. Write down any setting you cannot find.
2. **Categorize** every transaction using the guide below. Use the app the way you normally would. Note any rules you create by hand.
3. **Transfers:** two transfers each appear in two accounts (A with B, and A with E). Link each pair as a transfer if the app offers that. Otherwise, set both sides to Transfers.
4. **Reconcile** each account to its statement closing balance (below). Open the account, start the reconcile tool (the lock icon at the top right of the account's ledger), enter the closing balance, mark each transaction as cleared until the tool shows **All reconciled!**, then click **Lock transactions**.
5. Write down any error, including anything that looks wrong, missing or doubled.

Statement closing balances, 31 December 2026: A 3,710.69 · B 2,701.18 · C 81.02 · D -1,099.14 · E 9,829.05.

**Category guide (use these):**

- ACME PAYROLL, PARTNER PAYROLL CO: **Income**
- REWARDS CASHBACK: **Other income**
- RIVERSIDE HOMES RENT, ROOF CLEANERS LLC (home repair): **Housing**
- GREENLEAF MARKET #214: **Groceries**
- BLUE CAFE, CAFE SOLARIS: **Dining**
- CITYBIKE SHARE, FUEL STOP 7: **Transport**
- NORTHSTAR POWER CO, WATERWORKS UTILITY, MOBILE TELCO: **Utilities**
- STREAMBOX PLUS: **Subscriptions**
- PHARMA PLUS: **Health**
- LUNA BOOKS, LUNA BOOKS REFUND, HARDWARE DEPOT 0931, CAMERA SHOP NORTH: **Shopping**
- ATM CASH WITHDRAWAL: **Cash**
- MONTHLY ACCOUNT FEE, BANK SERVICE CHARGE: **Fees**
- ANNUAL INSURANCE PREMIUM: **Insurance**
- INTEREST PAID: **Interest**
- The four TRANSFER rows: **Transfers** (see step 3)

**Limits and help.** Stop at 45 minutes. You may use the app's own help. Note roughly how long you spent reading it. Do not use other websites or videos.

**After the task, ask:** (1) Would you do this every month? yes / no / not sure. (2) Which step was slowest, and why? Answers must not contain names or account numbers.

## Frozen data

The five exports, the scoring key and the account summary stay outside the repository until the sessions are over. Publishing them earlier would show participants which rows are tricky. Their SHA-256 hashes are published here now, over the exact bytes. When the files are published with the results, anyone can check that they were not changed after this protocol was frozen. Any change is a deviation and is recorded as one.

| File | SHA-256 |
| --- | --- |
| exports/bank-a-checking-2026-12.csv | `98657796d081d80a3a4f1aaa6ddccd47dd4eebf11d0593cecbc3916398de9679` |
| exports/bank-b-joint-2026-12.csv | `875e5dd684e733320b1e23520094e76aac3ff532ec44923058b569d2a0467d90` |
| exports/bank-c-bills-2026-12.csv | `412d1c726988b65d590997b99ec6c6423bb65db200e55ad07732e19a6408b5c0` |
| exports/bank-d-card-2026-12.csv | `4ff0952223e47f54c4f617faba2757aff66bf42c45b1b7c5676ef5ec6eb3a602` |
| exports/bank-e-savings-2026-12.csv | `5cf3b9688397ff5ff23975d83038d3613cfeeea8404ad020de83bf96ba98b31d` |
| scoring key (answer-key.csv) | `bdaff341e16d2911036cfdd92fe52f554779fb9591f276c283dd4db6f22b2aa3` |
| account summary (account-summary.csv) | `7eb5b18f94c6e4fb88272d5c13c75ce5ed9925f968bd190116b5a1e63b500c55` |

When the files are published, store them byte for byte, with no line-ending conversion, because the layouts are meant to differ.

## Status and next steps

- **On hold** until five participants are confirmed and the owner confirms the proposed stop signal.
- After the sessions: publish the results as a dated section of brief 19, together with the files and the scoring key. Check the hashes first.
- This protocol sets no gate for any product. A later product test would use the same files, the same PC type and the same task card, and report against this baseline median.
