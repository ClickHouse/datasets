# US campaign finance — every contribution and expenditure the FEC has published since 1980

Every itemised dollar in American federal politics since 1980: 293 million individual
contributions, 19.8 million campaign disbursements, and the candidates, committees and
transfers that connect them.

- Source: the FEC's [bulk downloads](https://www.fec.gov/data/browse-data/?tab=bulk-data) —
  about 23 GB of zips across 24 two-year cycles
- Coverage: **1980 to the cycle now running**
- Updates: weekly — the FEC amends filings continuously
- License: **public domain**, as works of the US government

The FEC asks that the data not be used to solicit contributions or for commercial purposes.
That is a restriction on what you do with it, not on who may have it.

## Tables

| Table | Rows | Description |
|---|---|---|
| `fec_individual_contributions` | 293,366,885 | one itemised gift from a person to a committee |
| `fec_committee_transfers` | 51,571,200 | money moving between committees |
| `fec_operating_expenditures` | 19,808,158 | what campaigns spent it on |
| `fec_committee_contributions` | 7,868,741 | PAC and party money, with the candidate named |
| `fec_committees` | 298,651 | every registered committee, per cycle |
| `fec_candidates` | 130,905 | everyone who filed to run, per cycle |
| `fec_candidate_committee_links` | 82,835 | which committees a candidate authorised |
| `fec_files` | | the loader's ledger |

## Itemised, which is not the same as all

A committee only has to name a contributor once their total for the cycle passes **$200**.
Everything below that is in the committee's summary totals and in none of these tables, so
`count()` is a count of itemised gifts, not of donors and not of donations.

The threshold is also why the row counts explode: itemised contributions go from 2.1 million
in 2014 to 20.1 million in 2016 and 67.9 million in 2020, while the **median gift falls from
$500 to $27**. Online conduits made it worth itemising a twenty-dollar donation, and the file
stopped being a record of people who write cheques.

The largest single itemised contributions ever filed are both $125,000,000: Michael Bloomberg
to his own 2020 presidential campaign, and George Soros to his own super PAC in 2021.

## The top recipients are not candidates

ActBlue took $1.65 billion across 9.9 million contributions in the 2024 cycle, and WinRed
$635 million. They are conduits: the money passes through them to the campaigns underneath,
so their totals are everybody else's money counted once on the way past. Filter on
`committee_type` or join to `fec_candidates` if you want the campaigns themselves.

## Free text is free text

`occupation`, `employer` and `purpose` are typed by whoever filed the report. The same job
appears a dozen ways, `RETIRED` is the single most common occupation in every modern cycle,
and `purpose` is a thousand variations on "MEDIA BUY" and "CATERING". Normalising it is the
work; these tables hold what was filed.

## Loading it: three things the source does

**The bulk files are pipe-delimited with no quoting**, which is simple until a value contains
a backslash — 14 rows of the 1980 contributions file end an employer name with one — and in
TSV a trailing backslash escapes the following tab and merges two columns. ClickHouse's
`CustomSeparated` with `Raw` escaping reads the whole line into the first field, and with CSV
escaping the 122 rows containing a double quote are misparsed, so the loader escapes
backslashes and tabs itself before turning pipes into tabs.

**The contribution zips contain the same data twice.** From 2012 each holds the complete
`itcont.txt` *and* a `by_date/` directory splitting it into a dozen date ranges — 14 files for
2018, of which `itcont.txt` is all 21,730,731 rows and each slice is about two million. Taking
the first file `find` returns loads a twelfth of the cycle, and the row count still reconciles,
because it reconciles against the slice. Every cycle is now checked against `wc -l` of the
top-level file.

**`oppexp` disagrees with its own documentation.** Its date is `MM/DD/YYYY` where the
contribution files use `MMDDYYYY`, and every file from 2004 to 2026 has 26 columns where the
published header declares 25.

## See also

- [`govinfo`](../govinfo/) — the bills introduced by the people this money elected
- [`sec_financials`](../sec_financials/) — the other large body of US filings here
