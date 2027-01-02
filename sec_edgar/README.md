# sec_edgar — every SEC filing since 1993, insider trades, institutional holdings, private placements

The parts of SEC EDGAR that [`sec_financials`](../sec_financials/) (the numbers inside 10-Ks and
10-Qs) and [`edgar_logs`](../edgar_logs/) (who read what) do not have:

- **the filing index**: every filing EDGAR has disseminated since 1993 — 27.5 million rows of
  who filed which form on what day, and with it the acceptance time, 8-K item numbers and primary
  document of each;
- **the company register**: every one of the million entities that has ever filed, with its
  current and former names, industry, addresses, state of incorporation, tickers and exchanges;
- **insider transactions**: every Form 3, 4 and 5 since 2006 — what directors, officers and
  ten-per-cent holders bought, sold, were granted and held;
- **institutional holdings**: every position on every Form 13F since 2013 — what each manager
  with more than $100 million of US equities held at each quarter-end;
- **private placements**: every Form D since 2008 — who raised how much, under which exemption,
  through which brokers, with which executives named.

- License: **public domain** (works of the US government). The SEC's own statement: "Information
  presented on www.sec.gov is considered public information and may be copied or further
  distributed by users of the web site without the SEC's permission"
  ([sec.gov/privacy](https://www.sec.gov/privacy)).
- Sources:
  - [full-index](https://www.sec.gov/Archives/edgar/full-index/) — `<year>/QTR<n>/master.gz`, 136 files, 345 MB
  - [submissions.zip](https://www.sec.gov/Archives/edgar/daily-index/bulkdata/submissions.zip) — the submissions API in bulk, 1.6 GB, rebuilt nightly
  - [Insider Transactions Data Sets](https://www.sec.gov/data-research/sec-markets-data/insider-transactions-data-sets) — 83 quarterly zips, 2006q1 on, 0.93 GB
  - [Form 13F Data Sets](https://www.sec.gov/data-research/sec-markets-data/form-13f-data-sets) — 54 zips, 2013q2 on, 3.05 GB
  - [Form D Data Sets](https://www.sec.gov/data-research/sec-markets-data/form-d-data-sets) — 75 quarterly zips, 2008q1 on, 0.20 GB
- Updates: daily. The index and the register are rebuilt every day (the SEC regenerates both
  nightly); new data-set zips — a few a quarter — are appended when their listing page shows them.

## Tables

Counts as of 2026-11-28, measured on the source files. About 226 million rows in all.

| Table | Rows | Description |
|---|---|---|
| `sec_edgar_filings` | 27,466,231 | the quarterly full index: CIK, name at the time, form, date, accession number |
| `sec_edgar_filing_details` | 27,464,693 | per filing: acceptance time, report date, act, file number, 8-K items, size, XBRL flags, primary document |
| `sec_edgar_companies` | 994,712 | per CIK: name, former names with dates, SIC, addresses, incorporation, tickers, exchanges, EIN |
| `sec_edgar_insider_submissions` | 4,496,561 | one per Form 3/4/5: issuer, form, dates, remarks |
| `sec_edgar_insider_owners` | 4,874,337 | the reporting persons of each form and their relationship to the issuer |
| `sec_edgar_insider_nonderiv_trans` | 7,353,719 | Table I transactions: shares bought, sold, granted, given |
| `sec_edgar_insider_deriv_trans` | 2,757,824 | Table II transactions: options, RSUs, warrants |
| `sec_edgar_insider_nonderiv_holdings` | 2,407,604 | Table I holdings |
| `sec_edgar_insider_deriv_holdings` | 1,761,313 | Table II holdings |
| `sec_edgar_insider_footnotes` | 9,493,188 | the footnote text the `*_fn` columns point to |
| `sec_edgar_insider_signatures` | 4,793,015 | who signed |
| `sec_edgar_13f_submissions` | 409,685 | one per 13F: manager CIK, quarter, type |
| `sec_edgar_13f_coverpages` | 409,685 | manager name and address, amendment type |
| `sec_edgar_13f_holdings` | 124,012,468 | one per position: CUSIP, issuer, value, shares, put/call, discretion, voting authority |
| `sec_edgar_13f_summary_pages` | 326,126 | declared position count and total value |
| `sec_edgar_13f_other_managers`, `_other_managers2` | 207,051 + 163,101 | managers reporting for or included in a report |
| `sec_edgar_13f_signatures` | 409,685 | signature blocks |
| `sec_edgar_formd_submissions` | 778,966 | one per Form D |
| `sec_edgar_formd_issuers` | 790,868 | the issuers, with former names and entity type |
| `sec_edgar_formd_offerings` | 778,966 | what is offered, the exemption, the amounts, the investors, the fees |
| `sec_edgar_formd_related_persons` | 2,987,521 | executives, directors and promoters named on the form |
| `sec_edgar_formd_recipients` | 432,158 | brokers and finders paid commissions |
| `sec_edgar_formd_signatures` | 786,564 | signature blocks |
| `sec_edgar_index_files` | 136 per build | which index files built `sec_edgar_filings`, with their own row counts |
| `sec_edgar_units` | one per table per zip | the data-set load ledger: lines in each file and rows loaded |

Every table joins on `accession_number`, and every CIK column — `cik`, `issuer_cik`,
`owner_cik` — joins `sec_edgar_companies.cik`. CIK 0 is the SEC's own placeholder filers
(9999999990, short-sale reports, and 9999999996), whose ids do not fit the column. The
data-set tables keep the SEC's column names, lower-cased and with underscores where the SEC ran
words together, and every one has a `unit` column naming the zip its rows came from.

## The filing index and the filing details

`sec_edgar_filings` is the SEC's quarterly `master.idx`, all of it: one row per CIK per filing
per form type. A filing made jointly — a merger proxy, a tender offer — has a row under each
filer, so `count()` counts (filer, filing) pairs, not filings; `uniqExact(accession_number)` is
the number of filings. `company` is the name the filer had **when it filed**: Apple's 1990s
filings say `APPLE COMPUTER INC`.

The document is at `https://www.sec.gov/Archives/edgar/data/<cik>/<accession_number>.txt`.

`sec_edgar_filing_details` lists the same filings from the SEC's submissions export, which knows
more about each: the second EDGAR accepted it (in UTC — the filing's index page shows the same
instant in Eastern time), the period it reports on, the act and file number, the size, the
primary document, and for an 8-K the **item numbers** — 2.02 results, 5.02 an executive or
director leaving or arriving, 1.01 a material agreement — which is how anyone finds a kind of
event without reading the documents. Both tables are rebuilt from scratch every day.

## Insider transactions (Forms 3, 4, 5)

Four tables hold the substance: transactions and holdings, each split as the forms split them —
Table I for the shares themselves, Table II for derivatives. Each carries the issuer's CIK and
ticker and the filing date from its filing, so a company's insider activity needs no join:

```sql
SELECT trans_date, trans_code, trans_shares, trans_price_per_share, shares_owned_following
FROM datasets.sec_edgar_insider_nonderiv_trans
WHERE issuer_cik = 1318605 AND trans_code IN ('P', 'S')    -- Tesla, open-market trades
ORDER BY trans_date DESC LIMIT 20
```

**Most rows are not trades.** `trans_code` P (open-market purchase) and S (sale) are the
market transactions; A (grant), M (option exercise), F (shares withheld for tax), G (gift) and
the rest are compensation and bookkeeping. **Amendments are rows too**: a `4/A` restates a
Form 4, and counting both double-counts; filter on `document_type`. Prices and share counts are
as the insider typed them, and a few are typos by orders of magnitude.

The people are in `sec_edgar_insider_owners`: a reporting person's own CIK, name, relationship
(`Director`, `Officer`, `TenPercentOwner`, `Other`, comma-separated when several apply), title,
and the address they gave. The `*_fn` columns name footnotes (`F1`, `F2,F3`) whose text is in
`sec_edgar_insider_footnotes` — 10b5-1 trading plans, weighted average prices, which trust holds
what.

## Institutional holdings (Form 13F)

`sec_edgar_13f_holdings` is one row per security per manager per report, with the manager's CIK,
the filing date, the quarter (`period_of_report`) and the form type copied from the filing.

**`value` changed units on 2023-01-03.** Before it, managers reported market value in thousands
of dollars; from then on in dollars — the SEC's readme says so, and publishes the column as filed.
`value_usd` is dollars throughout, decided by the filing date; use it.

**Amendments.** A `13F-HR/A` either restates a report or adds holdings to it
(`sec_edgar_13f_coverpages.amendment_type`). Summing every row of a quarter counts restated
positions twice; the simple correct query takes `submission_type = '13F-HR'` and accepts that
late additions are missed. A `13F-NT` is a notice that another manager reports the holdings and
has none of its own.

**Options are positions too**: `put_call` is `PUT` or `CALL` for an option position, and its
value is the underlying's.

The data sets were quarterly until 2023q4 and since 2024 cover three-month *filing* windows
(`01mar2026-31may2026`), so a reporting quarter's filings span two units; select on
`period_of_report`, not `unit`.

## Private placements (Form D)

A company selling securities without registering them — a venture round, a hedge fund taking new
money, a real estate syndication — must file a Form D within fifteen days of the first sale.
`sec_edgar_formd_offerings` has what it said: the industry group, the exemption
(`federal_exemptions_items_list`: `06b` is Rule 506(b), `06c` 506(c), `3C.1`/`3C.7` the fund
exclusions), the amount offered and sold, the number of investors, and the commissions.
`total_offering_amount` is NULL where the filer wrote **Indefinite** — common for funds — and the
word survives in `total_offering_amount_raw`. Amendments (`is_amendment`) repeat the offering
with updated amounts.

`sec_edgar_formd_related_persons` names each issuer's executive officers, directors and
promoters, with an address that is usually the company's.

## About the people in this data

Forms 3, 4, 5 and D are disclosures the law requires of named people: the insiders of public
companies and the officers of companies raising private money. Their names, roles and the
addresses they gave are published by the SEC on every form, and they are here as the SEC
publishes them. Nothing is joined to anything outside EDGAR.

## How it is loaded

```
sec_edgar/populate/run.sh                      # everything: about 4.5 GB of downloads, a few hours
SEC_PARTS="index companies" sec_edgar/populate/run.sh
SEC_PARTS=insider SEC_ONLY=2026q1 sec_edgar/populate/run.sh   # one zip, a smoke test
```

**The SEC wants to know who is asking.** Every request carries a `User-Agent` naming the project
and a contact address (`SEC_UA`), and the loader keeps under the SEC's ten requests a second. A
403 or 429 is a block, not a missing file: it raises a marker in the state directory, every
worker stops making requests, and the run fails rather than turning the rest of the queue into
warnings.

**The files are not quite TSV.** A field containing a tab or a quote is wrapped in double quotes
CSV-style, and backslashes are literal (`GLADSTONE INVESTMENT CORPORATION\DE`). They are read as
`CustomSeparated` with CSV escaping — the same as `sec_financials` — and on every file of every
zip the rows parsed equal the lines, header excluded.

**Columns are read by position, mapped by header.** Every column is read as a string and
converted explicitly; the header of every file is matched against the loader's list of the
columns it expects, and an unknown or missing column stops the unit. Two such changes are in the
history: `AFF10B5ONE` (a Rule 10b5-1 plan flag) arrived in the insider submissions in 2023 and is
NULL before; the column the readme calls `EQUITY_SWAP_INVOLVED_FN` is spelled
`EQUITY_SWAP_TRANS_CD_FN` in every file.

**Dates outside 1900-2299 are NULL.** Insiders type years like `0012` and `2500`; Date32 would
clamp them onto its limits silently, the trap that put 145 facts of `sec_financials` on
2149-06-06.

**A zip is a unit.** All of its tables load or none do, each insert has a query id derived from
the zip and the table alone, and the ledger row is written last. A retry first removes what an
earlier attempt with the same ids left, then checks that the zip has no rows left in any table,
and stops with an error if it does rather than loading on top of them. The monitor reconciles
every table against the ledger zip by zip, and the ledger against each file's own line count.

**The index and the register are replaced, not appended.** The SEC regenerates every quarterly
index file — all 136 had the same night's Last-Modified when this was written — so the loader
keeps local copies, compares each file's ETag (its MD5) with them, downloads what moved, and
rebuilds the table in a staging table. The register is rebuilt whenever `submissions.zip` has a
new ETag, which is every day.

## What is not here

- **The filings themselves.** The documents are tens of terabytes; the index points to each one.
- **N-PORT** (monthly portfolio holdings of mutual funds and ETFs, 2019 on): 28 quarterly zips,
  11.9 GB zipped, around thirty tables per zip. Left for a later addition; it would be the largest
  part of this dataset by far.
- **Form N-MFP, N-CEN, Form ADV and the other DERA data sets** — likewise.
- **`company_tickers.json`**: the SEC's ticker list is the same information as `tickers` and
  `exchanges` in `sec_edgar_companies`, for the 10,400 filers that have one.
- **XBRL financial statements** are [`sec_financials`](../sec_financials/).

## See also

- [`sec_financials`](../sec_financials/) — the numbers in the 10-Ks and 10-Qs these filings point to
- [`edgar_logs`](../edgar_logs/) — who read EDGAR, 2003-2017; `edgar_filers` is the older name list
- [`stocks`](../stocks/) — prices
