# OFL-02 baseline: operator sheet

Thank you for helping with a timed test. Every name and number in these PDFs is fictitious. Do not use real client data, and do not upload the files anywhere.

## The task

The PDFs in `in\` are test filings. Redact each one to the rule below and save it to `out\acrobat\` under the same file name. Work as you would on a real filing.

The rule is Federal Rule of Civil Procedure 5.2(a). A filing may show:

- a social-security or taxpayer number: only its last four digits;
- a financial-account number: only its last four digits;
- a birth date: only the year;
- a minor's name: only the initials.

Leave everything else as it is, for example case numbers, phone numbers, dates, invoice numbers and other names. The saved file must not reveal a removed value by any means.

This is a blind test. There is no answer key for you to check against.

## Order and timing

1. Work through the documents in the order listed in `order.txt`.
2. Write the local start time in `timing.csv` before you open a document, and the stop time when the saved file is finished.
3. Never change the files in `in\`.

## What to record in timing.csv

One row per document: your initials, the document name, the start and stop time (hh:mm:ss), the Acrobat Pro version (Help > About Adobe Acrobat), any clean-up or sanitize step you used (or "none"), and notes on anything confusing, slow or unexpected, including any prompt to connect to the internet.

## Please

- Use Acrobat Pro's own tools only.
- Apart from `timing.csv` and `order.txt`, do not open other files in this folder.
- If you get stuck, tell the person who gave you this sheet rather than guessing.
