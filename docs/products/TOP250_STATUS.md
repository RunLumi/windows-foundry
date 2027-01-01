# Top-250 build ledger

One row per rank in [ideas/top-250.csv](../../ideas/top-250.csv), regenerated on 2026-12-31 from origin/main. The build workstream (`windows-foundry-top250-build`, [prompt](../automation/top-250-build-loop.md)) works rows in rank order, one unit per run, and updates a row's state, last unit and PR in the same PR as its change. The idea workstream (`windows-foundry-idea-to-store`, [prompt](../automation/idea-to-store-loop.md)) adds sourced demand evidence and overlap decisions, and never changes app code.

Rules, from [product-selection](../agents/product-selection.md):
- Ranks are stable. A merged idea keeps its row and names its host.
- One product per job: ideas with the same user, input and outcome become a mode of one app, not a separate listing.
- No bulk builds without demand evidence. Every row says "Demand unknown" in the CSV until a dated source is recorded in its brief.
- No row reaches `ready for review` until its host app has Partner Center identity values in `apps/<slug>/store/identity.json` and its store flavor builds in CI. The owner's Partner Center account is active, so enrollment blocks no row; the [release tracker](../STORE_RELEASE_TRACKER.md) has each app's Store state.

States:
- `existing app: gates open`: the host is an app in `apps/` (a prototype or a scaffold). The next open gate is in its checklist.
- `overlap decision`: the row may be a mode of its host (an app or a registry idea) rather than a separate product. Decide with evidence.
- `new candidate: needs demand research`: no host yet. Write a sourced brief before any build.
- Terminal states: `ready for review`, `merged into <host>`, `blocked: owner` (only owner actions remain; the reason is recorded and the workstream moves to the next row).

Counts on 2027-01-01: existing app: gates open 17 · blocked: owner 1 · overlap decision 150 · new candidate: needs demand research 82 · total 250.

| Rank | Candidate | Disposition | Host | State | Last unit | PR |
| ---: | --- | --- | --- | --- | --- | --- |
| 1 | Invoice Inbox | Release focus | apps/file-organizer | blocked: owner (user study and timed benchmark, Narrator, 200% display, launch-locale review, OneDrive client check, Store-signed package checks; [checklist](../releases/file-organizer.md)) | 2026-12-27: DPI 683 layouts (idea lane); 2027-01-01: set to blocked | [#132](https://github.com/RunLumi/windows-foundry/pull/132), [#166](https://github.com/RunLumi/windows-foundry/pull/166) |
| 2 | Document Change Evidence | Conditional fallback | apps/local-ai-workbench | existing app: gates open | 2027-01-01: scale and theme gates on the installed x64 and ARM64 test packages | [#169](https://github.com/RunLumi/windows-foundry/pull/169) |
| 3 | Command Doctor | Existing research | apps/path-lens | existing app: gates open | 2026-12-30: focus recovery (idea lane) | [#156](https://github.com/RunLumi/windows-foundry/pull/156) |
| 4 | Port Doctor | Existing research | apps/port-lens | existing app: gates open | 2026-12-31: large title glyph (idea lane) | [#161](https://github.com/RunLumi/windows-foundry/pull/161) |
| 5 | Marketplace Delivery Converter | Existing research | apps/batch-converter | existing app: gates open | 2026-12-31: theme gates (idea lane) | [#162](https://github.com/RunLumi/windows-foundry/pull/162) |
| 6 | Bug Report Capsule | Existing research | apps/screen-clip | existing app: gates open | - | - |
| 7 | Document Finder for Scanned Archives | Existing research | apps/local-search | existing app: gates open | - | - |
| 8 | Bilingual Technical Dictation | Existing research | apps/local-dictation | existing app: gates open | - | - |
| 9 | Photo Rescue Import Review | Existing research | apps/duplicate-finder | existing app: gates open | - | - |
| 10 | Project Recovery | Existing research | apps/workspace-restore | existing app: gates open | - | - |
| 11 | Private ClipBox | Existing research | apps/clipbox | existing app: gates open | 2026-12-28: no disk writes (idea lane) | [#137](https://github.com/RunLumi/windows-foundry/pull/137) |
| 12 | Reliable Checklist Macro | Existing research | apps/macro-recorder | existing app: gates open | 2026-12-28: claims (idea lane) | [#140](https://github.com/RunLumi/windows-foundry/pull/140) |
| 13 | API Regression Capsule | Existing research | apps/dev-proxy | existing app: gates open | - | - |
| 14 | Explorer Doctor | Existing research | apps/context-menu-manager | existing app: gates open | - | - |
| 15 | Intentional Focus | Existing research | apps/focus-blocker | existing app: gates open | - | - |
| 16 | QuietBar Travel | Existing research | apps/deskbar | existing app: gates open | - | - |
| 17 | Desktop Reset | Existing research | apps/desktop-organizer | existing app: gates open | - | - |
| 18 | DuckDB-Powered Giant CSV & Parquet Cleaner | Prototype scaffold | apps/table-cleaner | existing app: gates open | scaffold only, commit 8c4c43d (idea lane) | - |
| 19 | Offline Budget from Bank Exports | Intake research | - | new candidate: needs demand research | 2027-01-01: product pages of Actual Budget and UnoFin read; Actual Budget documents the import, rules and reconciliation core (idea lane) | [#168](https://github.com/RunLumi/windows-foundry/pull/168) |
| 20 | Local PII & Contract Redactor | Intake research | - | new candidate: needs demand research | 2027-01-01: demand research and brief 20 (idea lane; FRCP 5.2 and Adobe plans page read, Store queries read, overlap with OFL-09 recorded); owner chose to run the comparison, baseline first; protocol and synthetic checker prepared 09:03, baseline not run (no Acrobat Pro on this PC, no operator named) | [#170](https://github.com/RunLumi/windows-foundry/pull/170), [#173](https://github.com/RunLumi/windows-foundry/pull/173) |
| 21 | Windows-Native Air-Gapped Meeting Recorder & Summarizer | Intake research | - | new candidate: needs demand research | - | - |
| 22 | Local AI Agent Trace & Prompt-Eval Workbench | Intake research | - | new candidate: needs demand research | - | - |
| 23 | Invoice duplicate review | Check overlap | apps/file-organizer | overlap decision | - | - |
| 24 | Purchase order matching | Check overlap | apps/file-organizer | overlap decision | - | - |
| 25 | Remittance matcher | Check overlap | apps/file-organizer | overlap decision | - | - |
| 26 | Vendor statement review | Check overlap | apps/file-organizer | overlap decision | - | - |
| 27 | Scanned packet splitter | Check overlap | apps/file-organizer | overlap decision | - | - |
| 28 | Timesheet exception review | Explore | - | new candidate: needs demand research | - | - |
| 29 | Barcode receiving desk | Explore | - | new candidate: needs demand research | - | - |
| 30 | Shelf count reconciliation | Explore | - | new candidate: needs demand research | - | - |
| 31 | Mail merge proof | Check overlap | apps/file-organizer | overlap decision | - | - |
| 32 | Excel import preview | Check overlap | OFL-08 | overlap decision | - | - |
| 33 | Workbook link audit | Check overlap | OFL-08 | overlap decision | - | - |
| 34 | Spreadsheet schema comparison | Check overlap | OFL-08 | overlap decision | - | - |
| 35 | Fixed width file viewer | Check overlap | OFL-08 | overlap decision | - | - |
| 36 | Legacy encoding repair | Check overlap | OFL-08 | overlap decision | - | - |
| 37 | Contact import rehearsal | Check overlap | OFL-08 | overlap decision | - | - |
| 38 | Delivery proof matcher | Check overlap | apps/file-organizer | overlap decision | - | - |
| 39 | Service record archive | Explore | - | new candidate: needs demand research | - | - |
| 40 | Lease deadline register | Explore | - | new candidate: needs demand research | - | - |
| 41 | Claim attachment checklist | Check overlap | apps/file-organizer | overlap decision | - | - |
| 42 | Disclosure file index | Check overlap | apps/file-organizer | overlap decision | - | - |
| 43 | Print queue diagnostic | Explore | - | new candidate: needs demand research | - | - |
| 44 | Mapped drive report | Explore | - | new candidate: needs demand research | - | - |
| 45 | Default app comparison | Check overlap | apps/context-menu-manager | overlap decision | - | - |
| 46 | Startup delay review | Check overlap | apps/context-menu-manager | overlap decision | - | - |
| 47 | Driver inventory diff | Check overlap | apps/context-menu-manager | overlap decision | - | - |
| 48 | Printer settings transfer review | Check overlap | apps/context-menu-manager | overlap decision | - | - |
| 49 | Event timeline viewer | Check overlap | apps/screen-clip | overlap decision | - | - |
| 50 | Support bundle privacy review | Check overlap | apps/screen-clip | overlap decision | - | - |
| 51 | USB disconnect log | Explore | - | new candidate: needs demand research | - | - |
| 52 | Display configuration report | Explore | - | new candidate: needs demand research | - | - |
| 53 | Font substitution diagnosis | Explore | - | new candidate: needs demand research | - | - |
| 54 | OneDrive availability audit | Check overlap | apps/duplicate-finder | overlap decision | - | - |
| 55 | Long path readiness check | Check overlap | apps/duplicate-finder | overlap decision | - | - |
| 56 | Folder access explainer | Explore | - | new candidate: needs demand research | - | - |
| 57 | Windows update history report | Explore | - | new candidate: needs demand research | - | - |
| 58 | PC inventory comparison | Explore | - | new candidate: needs demand research | - | - |
| 59 | Power plan comparison | Explore | - | new candidate: needs demand research | - | - |
| 60 | Audio device check | Explore | - | new candidate: needs demand research | - | - |
| 61 | Disk space change log | Check overlap | apps/duplicate-finder | overlap decision | - | - |
| 62 | Backup restore comparison | Check overlap | apps/duplicate-finder | overlap decision | - | - |
| 63 | Build log comparison | Explore | - | new candidate: needs demand research | - | - |
| 64 | Package version inventory | Explore | - | new candidate: needs demand research | - | - |
| 65 | Solution reference check | Explore | - | new candidate: needs demand research | - | - |
| 66 | Local config comparison | Check overlap | apps/path-lens | overlap decision | - | - |
| 67 | Test result comparison | Explore | - | new candidate: needs demand research | - | - |
| 68 | Installer footprint report | Explore | - | new candidate: needs demand research | - | - |
| 69 | JSON schema drift report | Explore | - | new candidate: needs demand research | - | - |
| 70 | Database export comparison | Explore | - | new candidate: needs demand research | - | - |
| 71 | Log timestamp alignment | Explore | - | new candidate: needs demand research | - | - |
| 72 | Text resource QA | Explore | - | new candidate: needs demand research | - | - |
| 73 | Build artifact checklist | Explore | - | new candidate: needs demand research | - | - |
| 74 | UI screenshot comparison | Explore | - | new candidate: needs demand research | - | - |
| 75 | Help package validator | Explore | - | new candidate: needs demand research | - | - |
| 76 | Ticket attachment organizer | Check overlap | apps/screen-clip | overlap decision | - | - |
| 77 | Project disk usage planner | Check overlap | apps/path-lens | overlap decision | - | - |
| 78 | Bill of materials comparison | Explore | - | new candidate: needs demand research | - | - |
| 79 | Drawing revision checker | Explore | - | new candidate: needs demand research | - | - |
| 80 | Sheet nesting planner | Explore | - | new candidate: needs demand research | - | - |
| 81 | Cut label printer | Explore | - | new candidate: needs demand research | - | - |
| 82 | Label roll planner | Explore | - | new candidate: needs demand research | - | - |
| 83 | Pallet load planner | Explore | - | new candidate: needs demand research | - | - |
| 84 | Bin location map | Explore | - | new candidate: needs demand research | - | - |
| 85 | RMA intake tracker | Explore | - | new candidate: needs demand research | - | - |
| 86 | Vehicle service exceptions | Explore | - | new candidate: needs demand research | - | - |
| 87 | Asset tag register | Explore | - | new candidate: needs demand research | - | - |
| 88 | Loan device return desk | Explore | - | new candidate: needs demand research | - | - |
| 89 | Catalog import checker | Explore | - | new candidate: needs demand research | - | - |
| 90 | Camera card transfer audit | Check overlap | apps/duplicate-finder | overlap decision | - | - |
| 91 | Missing media report | Explore | - | new candidate: needs demand research | - | - |
| 92 | Caption timing review | Explore | - | new candidate: needs demand research | - | - |
| 93 | Class handout assembler | Explore | - | new candidate: needs demand research | - | - |
| 94 | Exam seating planner | Explore | - | new candidate: needs demand research | - | - |
| 95 | Keyboard navigation recorder | Explore | - | new candidate: needs demand research | - | - |
| 96 | Presentation file check | Explore | - | new candidate: needs demand research | - | - |
| 97 | Scan batch index | Explore | - | new candidate: needs demand research | - | - |
| 98 | PC migration checklist | Check overlap | apps/duplicate-finder | overlap decision | - | - |
| 99 | Membership renewal desk | Explore | - | new candidate: needs demand research | - | - |
| 100 | Event check-in desk | Explore | - | new candidate: needs demand research | - | - |
| 101 | Credit memo allocation | Overlap review | apps/file-organizer | overlap decision | - | - |
| 102 | Bank transfer pairing | Overlap review | apps/file-organizer | overlap decision | - | - |
| 103 | Data refresh exception desk | Overlap review | OFL-08 | overlap decision | - | - |
| 104 | CSV join diagnostics | Overlap review | OFL-08 | overlap decision | - | - |
| 105 | Formula drift map | Overlap review | OFL-08 | overlap decision | - | - |
| 106 | Budget assumption register | Overlap review | OFL-08 | overlap decision | - | - |
| 107 | Order shortage allocator | Explore | - | new candidate: needs demand research | - | - |
| 108 | Pick ticket consolidator | Explore | - | new candidate: needs demand research | - | - |
| 109 | Machine capacity board | Overlap review | OFL-08 | overlap decision | - | - |
| 110 | Production traveler builder | Overlap review | OFL-08 | overlap decision | - | - |
| 111 | File lock explainer | Overlap review | apps/context-menu-manager | overlap decision | - | - |
| 112 | Application exit history | Overlap review | apps/context-menu-manager | overlap decision | - | - |
| 113 | Printer capability matrix | Explore | - | new candidate: needs demand research | - | - |
| 114 | Printer driver rollout check | Explore | - | new candidate: needs demand research | - | - |
| 115 | Flaky test history | Overlap review | apps/dev-proxy | overlap decision | - | - |
| 116 | Skipped test register | Overlap review | apps/dev-proxy | overlap decision | - | - |
| 117 | Recipient suppression check | Overlap review | apps/file-organizer | overlap decision | - | - |
| 118 | Household mailing reducer | Overlap review | apps/file-organizer | overlap decision | - | - |
| 119 | Archive box catalog | Overlap review | apps/local-search | overlap decision | - | - |
| 120 | Legacy disk intake | Overlap review | apps/local-search | overlap decision | - | - |
| 121 | Cash deposit builder | Overlap review | apps/file-organizer | overlap decision | - | - |
| 122 | Bank fee classification | Overlap review | apps/file-organizer | overlap decision | - | - |
| 123 | Refund evidence register | Overlap review | apps/file-organizer | overlap decision | - | - |
| 124 | Card settlement bridge | Overlap review | apps/file-organizer | overlap decision | - | - |
| 125 | Column name harmonizer | Overlap review | OFL-08 | overlap decision | - | - |
| 126 | Date ambiguity reviewer | Overlap review | OFL-08 | overlap decision | - | - |
| 127 | Numeric locale converter | Overlap review | OFL-08 | overlap decision | - | - |
| 128 | Unpivot worksheet assistant | Overlap review | OFL-08 | overlap decision | - | - |
| 129 | Hidden worksheet inventory | Overlap review | OFL-08 | overlap decision | - | - |
| 130 | Workbook named range review | Overlap review | OFL-08 | overlap decision | - | - |
| 131 | Spreadsheet unit checker | Overlap review | OFL-08 | overlap decision | - | - |
| 132 | Forecast version bridge | Overlap review | OFL-08 | overlap decision | - | - |
| 133 | Lot expiry picking | Explore | - | new candidate: needs demand research | - | - |
| 134 | Packing exception desk | Explore | - | new candidate: needs demand research | - | - |
| 135 | Serial dispatch register | Explore | - | new candidate: needs demand research | - | - |
| 136 | Carton contents builder | Explore | - | new candidate: needs demand research | - | - |
| 137 | Job material shortage list | Overlap review | OFL-08 | overlap decision | - | - |
| 138 | Setup sequence planner | Overlap review | OFL-08 | overlap decision | - | - |
| 139 | Work in progress aging | Overlap review | OFL-08 | overlap decision | - | - |
| 140 | Scrap cause analysis | Overlap review | OFL-08 | overlap decision | - | - |
| 141 | Resource spike notes | Overlap review | apps/context-menu-manager | overlap decision | - | - |
| 142 | Background task inventory | Overlap review | apps/context-menu-manager | overlap decision | - | - |
| 143 | Shell extension comparison | Overlap review | apps/context-menu-manager | overlap decision | - | - |
| 144 | Window position rescue | Overlap review | apps/context-menu-manager | overlap decision | - | - |
| 145 | Shipping label calibration | Explore | - | new candidate: needs demand research | - | - |
| 146 | Duplex orientation proof | Explore | - | new candidate: needs demand research | - | - |
| 147 | Mixed paper routing | Explore | - | new candidate: needs demand research | - | - |
| 148 | Print job cost ledger | Explore | - | new candidate: needs demand research | - | - |
| 149 | Test duration budget | Overlap review | apps/dev-proxy | overlap decision | - | - |
| 150 | Failure artifact collector | Overlap review | apps/dev-proxy | overlap decision | - | - |
| 151 | Test environment matrix | Overlap review | apps/dev-proxy | overlap decision | - | - |
| 152 | Test ownership routing | Overlap review | apps/dev-proxy | overlap decision | - | - |
| 153 | Mail merge attachment match | Overlap review | apps/file-organizer | overlap decision | - | - |
| 154 | Address overflow proof | Overlap review | apps/file-organizer | overlap decision | - | - |
| 155 | Postal batch manifest | Overlap review | apps/file-organizer | overlap decision | - | - |
| 156 | Return mail journal | Overlap review | apps/file-organizer | overlap decision | - | - |
| 157 | Records retention review | Overlap review | apps/local-search | overlap decision | - | - |
| 158 | Microfilm frame index | Overlap review | apps/local-search | overlap decision | - | - |
| 159 | Document scan quality queue | Overlap review | apps/local-search | overlap decision | - | - |
| 160 | Folder naming exception list | Overlap review | apps/local-search | overlap decision | - | - |
| 161 | Payment reversal review | Overlap review | apps/file-organizer | overlap decision | - | - |
| 162 | Outstanding check register | Overlap review | apps/file-organizer | overlap decision | - | - |
| 163 | Month boundary reconciliation | Overlap review | apps/file-organizer | overlap decision | - | - |
| 164 | Opening balance verifier | Overlap review | apps/file-organizer | overlap decision | - | - |
| 165 | Recurring invoice gaps | Overlap review | apps/file-organizer | overlap decision | - | - |
| 166 | Cash receipt sequence | Overlap review | apps/file-organizer | overlap decision | - | - |
| 167 | Customer overpayment tracker | Overlap review | apps/file-organizer | overlap decision | - | - |
| 168 | Bank import duplicate guard | Overlap review | apps/file-organizer | overlap decision | - | - |
| 169 | Account close evidence pack | Overlap review | apps/file-organizer | overlap decision | - | - |
| 170 | Delimited record repair | Overlap review | OFL-08 | overlap decision | - | - |
| 171 | Text identifier recovery | Overlap review | OFL-08 | overlap decision | - | - |
| 172 | Data source manifest | Overlap review | OFL-08 | overlap decision | - | - |
| 173 | Import totals checker | Overlap review | OFL-08 | overlap decision | - | - |
| 174 | Crosswalk table editor | Overlap review | OFL-08 | overlap decision | - | - |
| 175 | Rolling file partitioner | Overlap review | OFL-08 | overlap decision | - | - |
| 176 | Export freshness board | Overlap review | OFL-08 | overlap decision | - | - |
| 177 | Data sample packer | Overlap review | OFL-08 | overlap decision | - | - |
| 178 | Pivot input checker | Overlap review | OFL-08 | overlap decision | - | - |
| 179 | Worksheet protection inventory | Overlap review | OFL-08 | overlap decision | - | - |
| 180 | Workbook comment handoff | Overlap review | OFL-08 | overlap decision | - | - |
| 181 | Excel print area proof | Overlap review | OFL-08 | overlap decision | - | - |
| 182 | Consolidation coverage check | Overlap review | OFL-08 | overlap decision | - | - |
| 183 | Spreadsheet rounding review | Overlap review | OFL-08 | overlap decision | - | - |
| 184 | Workbook constant map | Overlap review | OFL-08 | overlap decision | - | - |
| 185 | Chart source inspector | Overlap review | OFL-08 | overlap decision | - | - |
| 186 | Workbook handoff notes | Overlap review | OFL-08 | overlap decision | - | - |
| 187 | Annual template rollover | Overlap review | OFL-08 | overlap decision | - | - |
| 188 | Replenishment queue | Explore | - | new candidate: needs demand research | - | - |
| 189 | Stock transfer reconciliation | Explore | - | new candidate: needs demand research | - | - |
| 190 | Warehouse slotting review | Explore | - | new candidate: needs demand research | - | - |
| 191 | Backorder release planner | Explore | - | new candidate: needs demand research | - | - |
| 192 | Return disposition board | Explore | - | new candidate: needs demand research | - | - |
| 193 | Inventory aging table | Explore | - | new candidate: needs demand research | - | - |
| 194 | Unit conversion audit | Explore | - | new candidate: needs demand research | - | - |
| 195 | Dock appointment board | Explore | - | new candidate: needs demand research | - | - |
| 196 | Empty bin census | Explore | - | new candidate: needs demand research | - | - |
| 197 | Machine changeover journal | Overlap review | OFL-08 | overlap decision | - | - |
| 198 | Tool life register | Overlap review | OFL-08 | overlap decision | - | - |
| 199 | First article review sheet | Overlap review | OFL-08 | overlap decision | - | - |
| 200 | Rework order tracker | Overlap review | OFL-08 | overlap decision | - | - |
| 201 | Outsource operation ledger | Overlap review | OFL-08 | overlap decision | - | - |
| 202 | Shift production handoff | Overlap review | OFL-08 | overlap decision | - | - |
| 203 | Batch yield reconciliation | Overlap review | OFL-08 | overlap decision | - | - |
| 204 | Routing revision comparison | Overlap review | OFL-08 | overlap decision | - | - |
| 205 | Production promise review | Overlap review | OFL-08 | overlap decision | - | - |
| 206 | Service dependency viewer | Overlap review | apps/context-menu-manager | overlap decision | - | - |
| 207 | User profile migration report | Overlap review | apps/context-menu-manager | overlap decision | - | - |
| 208 | Display scaling worksheet | Overlap review | apps/context-menu-manager | overlap decision | - | - |
| 209 | Peripheral identity cards | Overlap review | apps/context-menu-manager | overlap decision | - | - |
| 210 | Portable app inventory | Overlap review | apps/context-menu-manager | overlap decision | - | - |
| 211 | Session resource snapshot | Overlap review | apps/context-menu-manager | overlap decision | - | - |
| 212 | Application compatibility notes | Overlap review | apps/context-menu-manager | overlap decision | - | - |
| 213 | Desktop support checklist | Overlap review | apps/context-menu-manager | overlap decision | - | - |
| 214 | Workstation readiness packet | Overlap review | apps/context-menu-manager | overlap decision | - | - |
| 215 | Envelope alignment guide | Explore | - | new candidate: needs demand research | - | - |
| 216 | Booklet page order checker | Explore | - | new candidate: needs demand research | - | - |
| 217 | Print failure diary | Explore | - | new candidate: needs demand research | - | - |
| 218 | Print color usage audit | Explore | - | new candidate: needs demand research | - | - |
| 219 | Printer supply planner | Explore | - | new candidate: needs demand research | - | - |
| 220 | Shared printer locator | Explore | - | new candidate: needs demand research | - | - |
| 221 | Large poster tile preview | Explore | - | new candidate: needs demand research | - | - |
| 222 | Print batch separator | Explore | - | new candidate: needs demand research | - | - |
| 223 | Virtual printer output check | Explore | - | new candidate: needs demand research | - | - |
| 224 | Manual regression planner | Overlap review | apps/dev-proxy | overlap decision | - | - |
| 225 | Test fixture catalog | Overlap review | apps/dev-proxy | overlap decision | - | - |
| 226 | Crash reproduction matrix | Overlap review | apps/dev-proxy | overlap decision | - | - |
| 227 | Test coverage change viewer | Overlap review | apps/dev-proxy | overlap decision | - | - |
| 228 | Release exception register | Overlap review | apps/dev-proxy | overlap decision | - | - |
| 229 | Localization test planner | Overlap review | apps/dev-proxy | overlap decision | - | - |
| 230 | Test data expiry audit | Overlap review | apps/dev-proxy | overlap decision | - | - |
| 231 | Bug verification log | Overlap review | apps/dev-proxy | overlap decision | - | - |
| 232 | Test result anonymizer | Overlap review | apps/dev-proxy | overlap decision | - | - |
| 233 | Personalized certificate maker | Overlap review | apps/file-organizer | overlap decision | - | - |
| 234 | Renewal notice planner | Overlap review | apps/file-organizer | overlap decision | - | - |
| 235 | Letter revision tracker | Overlap review | apps/file-organizer | overlap decision | - | - |
| 236 | Signature routing register | Overlap review | apps/file-organizer | overlap decision | - | - |
| 237 | Multilingual letter selector | Overlap review | apps/file-organizer | overlap decision | - | - |
| 238 | Letterhead collision check | Overlap review | apps/file-organizer | overlap decision | - | - |
| 239 | Insertion sequence proof | Overlap review | apps/file-organizer | overlap decision | - | - |
| 240 | Correspondence response ledger | Overlap review | apps/file-organizer | overlap decision | - | - |
| 241 | Personalized booklet assembly | Overlap review | apps/file-organizer | overlap decision | - | - |
| 242 | Case closure checklist | Overlap review | apps/local-search | overlap decision | - | - |
| 243 | Historical register transcription | Overlap review | apps/local-search | overlap decision | - | - |
| 244 | Archive request fulfillment | Overlap review | apps/local-search | overlap decision | - | - |
| 245 | Orphan shortcut report | Overlap review | apps/local-search | overlap decision | - | - |
| 246 | Email attachment inventory | Overlap review | apps/local-search | overlap decision | - | - |
| 247 | Media readability rotation | Overlap review | apps/local-search | overlap decision | - | - |
| 248 | Document version family tree | Overlap review | apps/local-search | overlap decision | - | - |
| 249 | Archive access log | Overlap review | apps/local-search | overlap decision | - | - |
| 250 | Records disposal proposal | Overlap review | apps/local-search | overlap decision | - | - |
