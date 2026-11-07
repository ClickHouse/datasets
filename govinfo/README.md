# United States Congress

Every bill and resolution introduced in Congress since 2003: what it was called, who
introduced it, every action taken on it, the subjects the Congressional Research Service
assigned, and the CRS summary of what it does.

- Source: [govinfo BILLSTATUS bulk data](https://www.govinfo.gov/bulkdata/BILLSTATUS) — the
  Government Publishing Office's own machine-readable record, 96 zips and about 600 MB
- Coverage: **the 108th Congress (2003) to the one sitting now**
- Updates: daily — a bill's record changes whenever anything happens to it
- License: **public domain**, as works of the US government

## Tables

| Table | Description |
|---|---|
| `govinfo_bills` | one bill: title, sponsor, dates, latest action, whether it became law |
| `govinfo_bill_actions` | every step: referral, markup, votes, veto, signature |
| `govinfo_bill_sponsors` | the sponsor and every cosponsor, with the date each signed on |
| `govinfo_bill_subjects` | the CRS subject terms |
| `govinfo_bill_summaries` | the CRS plain-language summary, rewritten at each stage |
| `govinfo_files` | the loader's ledger |

All five join on `congress`, `bill_type` and `number`, and on `bill_id` — `118-hr-1` — which
is how a bill is cited everywhere else.

## Most bills are referred to a committee and never heard of again

That is the central fact of the dataset and it is visible in `action_count`: a bill with one
action was introduced and referred, and that was the end of it. Around 3% become law. If you
are counting "what Congress did", count `became_law`; if you are counting what it was asked
to do, count rows.

## What is not here

**The text of the bills.** BILLSTATUS is the record *about* a bill — who, when, what
happened. The text is a separate govinfo collection (`BILLS`), much larger, and is not
loaded. `govinfo_bill_summaries` is the next best thing and is often better for reading: the
Congressional Research Service writes a plain-language account of what a bill does, and
rewrites it each time the bill is amended.

The summary text is the HTML the CRS wrote. `extractTextFromHTML(text)` gives the prose.

## Thirteen records that are not bills

BILLSTATUS carries a few placeholders alongside the real thing — "Reserved for the Speaker",
"Reserved for the Minority Leader", and a handful of strays with a title and nothing else.
They have no bill type and no number, so they have no identity: eleven of them in the 117th
Congress collapse onto the same key. The loader skips them and counts them as `placeholders`
in its output. Thirteen rows across twelve congresses.

## The current congress changes every day

A congress sits for two years and govinfo revises a bill's record whenever anything happens
to it, so the update rebuilds all five tables from every congress rather than trying to work
out which of a hundred thousand bills moved. At 600 MB that is a few minutes.

## See also

- [`fec`](../fec/) — who paid for the campaigns of the people who introduce these
- [`courtlistener`](../courtlistener/) — what the courts did with the results
