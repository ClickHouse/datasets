# HackerOne reports — publicly disclosed bug bounty reports

15,316 vulnerability reports that companies received through [HackerOne](https://hackerone.com) and
later made public: who received each one, its title, the type of weakness, the bounty and the upvotes.
Collected since 2019 by [reddelexc/hackerone-reports](https://github.com/reddelexc/hackerone-reports),
which is known for its lists of top reports; this is the `data.csv` those lists are made from.

- Source: [github.com/reddelexc/hackerone-reports](https://github.com/reddelexc/hackerone-reports), `data.csv`
  and its git history
- Coverage: 430 programs, reports disclosed up to 2026-12-06
- Updates: weekly, Monday 05:50 UTC; the source commits about once a month
- License: **none stated** — see [License and attribution](#license-and-attribution)

## Tables

| Table | Rows | Description |
|---|---|---|
| `hackerone_reports` | 15.3 K | one per report: number, program, title, weakness, upvotes, bounty, first seen |

The text of a report is not here; the `url` column (an alias) links to it.

## Reading it

- **`first_seen` is not the disclosure date.** The source has no dates, so it is the date of the first
  commit of `data.csv` that lists the report, which can be weeks after the disclosure. 6,324 reports
  carry 2019-04-19, the first commit: they were disclosed at any time before it. Between April and
  November 2021 the source was not updated, so 905 reports carry 2021-11-06.
- **`id` grows with the submission date**, not the disclosure date: an old number can be a new disclosure.
- **A bounty of 0 is not proof that nothing was paid.** 12,071 reports have it. The source writes 0 both
  when there was no bounty and when the program does not show the amount. It gives no currency.
- **Votes and bounties are of different ages.** The source refreshes older reports at its own pace;
  every update here takes over its current values.
- **1,727 reports have no weakness.** The names are HackerOne's, mostly from CWE, and overlap: eight of
  them are about cross-site scripting, so match `weakness LIKE '%XSS%'`.
- **`██████`** in a title or a program name was redacted on HackerOne.
- **55 reports that older versions of the file listed are left out**, as the source removed them.
- Programs are under their current display name; Twitter's reports, for one, are under `X / xAI`.

## Queries

| # | Query |
|---|---|
| 01 | [What is loaded, by year](queries/01_what_is_loaded.sql) |
| 02 | [The most upvoted reports](queries/02_most_upvoted.sql) |
| 03 | [What each type of weakness pays](queries/03_what_each_weakness_pays.sql) |
| 04 | [Programs and their most common weakness](queries/04_programs.sql) |
| 05 | [The words of the titles](queries/05_words_in_titles.sql) |

## How it is loaded

`populate/run.sh` and `update/run.sh` do the same: clone the repository, read every version of
`data.csv` with [`parse.py`](parse.py) for the first-seen dates, and replace the table with the newest
version through a staging table. It takes seconds, and does nothing when there is no new commit. The
repository is mirrored to `raw/hackerone_reports/` as a git bundle.

## License and attribution

The source repository states no license. Credit
[reddelexc/hackerone-reports](https://github.com/reddelexc/hackerone-reports). The reports were
published on HackerOne by the programs and the researchers who wrote them.
