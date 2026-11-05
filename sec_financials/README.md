# SEC Financial Statement Data Sets — every number in every US public company's filings

~220 million tagged facts from the 10-K, 10-Q and 20-F filings of every SEC registrant since
2009, derived by the SEC from the XBRL that filers are required to submit. The open substitute
for Compustat: no licence, no vendor, no seat count.

- Source: [sec.gov/dera/data/financial-statement-data-sets](https://www.sec.gov/dera/data/financial-statement-data-sets) —
  one zip per quarter, ~8 GB in total
- Coverage: **2009Q1 to the present**, a new quarter about a month after each one closes
- Updates: weekly; appends new quarters and touches nothing already loaded
- License: public domain (work of the US government). The SEC asks for a `User-Agent` with
  contact details and no more than ten requests a second; this loader sends one and fetches one
  file at a time.

## Tables

| Table | Rows | Description |
|---|---|---|
| `sec_financials` | ~220,000,000 | one tagged number from one filing |
| `sec_financials_presentation` | ~50,000,000 | where that number appeared in the statements |
| `sec_financials_submissions` | ~1,000,000 | one row per filing: company, form, dates |
| `sec_financials_tags` | ~400,000 | what each XBRL element means |
| `sec_financials_quarters` | ~69 | the load ledger |

## More than half the rows are breakdowns, not totals

This is the thing to understand before writing a query. The `segments` column carries the
dimensional qualifier a filer attached to a number — *this revenue is the Americas, this one is
iPhone, this one is the pension plan's level-3 assets* — and in 2024Q1, 1.9 million of 3.4
million rows have one. `coreg` does the same for a subsidiary co-registrant filing inside the
parent's document.

Sum a tag without excluding them and you add the parts to the whole:

```sql
SELECT round(sumIf(value, segments = '' AND coreg = '') / 1e9, 2) AS consolidated_bn,
       round(sum(value) / 1e9, 2)                                AS naive_sum_bn
FROM datasets.sec_financials AS n
INNER JOIN datasets.sec_financials_submissions AS s USING (adsh)
WHERE n.tag = 'RevenueFromContractWithCustomerExcludingAssessedTax'
  AND n.qtrs = 4 AND n.uom = 'USD' AND s.cik = 320193 AND s.fy = 2023;
```

**The consolidated figure is `segments = '' AND coreg = ''`.** Every query in
[`queries/`](queries/) says so explicitly. The monitor asserts both kinds are present, so that a
release which stopped populating `segments` could not silently change every answer.

## `qtrs` separates a balance sheet from an income statement

`0` is a point in time — assets, cash, shares outstanding, measured *at* `ddate`. `1` is the
quarter ending at `ddate`, `4` the year ending there. Mixing them adds a company's annual
revenue to its quarterly revenue. In 2024Q1 the split is 1.5 M instants, 1.5 M annual, 237 k
quarterly, and a tail of 2-, 3- and 5-to-8-quarter spans from transition periods and odd fiscal
years.

## Filers typo the year, and the typo arrives in two columns

A handful of periods are impossible: `ddate` runs from 1011-12-31 to 2923-12-31, because
somebody wrote 22011231 where they meant 20131231 and the SEC published it as filed. The same
typo comes back a second time in `qtrs`, which the SEC *derives* from the declared period — the
filing with `ddate` 2201-12-31 carries `qtrs` 740, and the worst of them 7,288, which is 1,822
years of accounting.

Both columns are wide enough to hold what was written: `ddate` is `Date32` and `qtrs` is
`UInt16`. That is deliberate. `Date` tops out at 2149-06-06 and `toDateOrNull` *saturates*
rather than refusing — the `OrNull` means "null if this is not a date", not "null if it is out
of range" — so 145 facts used to sit on exactly 2149-06-06 and read as data. Dates before 1970
clamped the other way onto 1970-01-01, which is also what the loader uses for "no usable date",
so the two were indistinguishable. Now a period that cannot be true looks untrue:

```sql
WHERE ddate BETWEEN '1990-01-01' AND today()   -- the sane ones
```

## Value is nullable and about 3.6% of it is null

A filer can tag a fact as present without a number. Null, not zero — a missing liability is not a
liability of nothing.

## The files are not quite TSV, and the difference is 304 rows a quarter

The SEC calls them tab-delimited and almost every row is. But a `segments` value containing a tab
is wrapped in double quotes, CSV-style:

```
"InvestmentIdentifier=Ocular Therapeutix, Inc.,<TAB>Pharma-ceuticals, First Lien Senior Secured Term Loan;"
```

`TabSeparatedRaw` does no unquoting, sees the extra tab, and fails the entire file with *"Tab
found where line feed is expected"*. Plain `TabSeparated` would instead treat the backslashes
that appear in `tag.txt` and `pre.txt` as escape introducers. ClickHouse refuses `CSV` with a tab
delimiter outright. What is actually correct is `CustomSeparated` with a tab field delimiter and
CSV escaping — it unquotes, so the embedded tab stays inside the field, and it leaves backslashes
alone. Verified against the whole of 2024Q1: 3,428,694 records, exactly the line count.

## Loading

```
sec_financials/populate/run.sh        # ~8 GB, ~69 quarters, a few hours
SEC_ONLY=2024q1 sec_financials/populate/run.sh
```

A quarter is the unit of work and all four of its files must load, with every row accounted for:
the ledger keeps both the line count of each source file and what `query_log` says arrived, and
the loader refuses to record a quarter unless they are equal. A quarter that failed part way
undoes every insert it had already landed — a quarter with its numbers but not its submissions
is a quarter whose numbers cannot be attributed to a company.

`sec_financials_tags` is the one exception to row-count reconciliation. It is a
`ReplacingMergeTree` keyed on `(tag, version)`, so `us-gaap/2023` arriving in every quarter of
2023 and 2024 collapses to one row rather than accumulating sixty copies, and the monitor asserts
the table is *smaller* than the sum of its loads.

The SEC never revises a published quarter — a correction arrives as an amended filing inside a
later quarter — so the weekly update is a pure append with nothing to reconcile.

## What is not here

The insider forms that name individuals (3, 4, 5) are a different SEC publication and are not
loaded. The filers in this dataset are corporations, and the addresses in
`sec_financials_submissions` are the registered business and mailing addresses the SEC publishes
with every filing.

## See also

- [`edgar_logs`](../edgar_logs/) — who *read* these filings, from EDGAR's access logs
- [`world_bank_wdi`](../world_bank_wdi/), [`baci`](../baci/) — the macro and trade side
- [`stocks`](../stocks/) — prices, where this is fundamentals
