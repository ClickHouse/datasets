# senate_lda — every federal lobbying filing since 1999

The Lobbying Disclosure Act database of the US Senate Office of Public Records: about 2.0 million
registrations and quarterly activity reports, flattened into who lobbied, for whom, on which
issues, contacting which agencies, through which lobbyists — with the government jobs those
lobbyists used to hold — and for how much; plus 0.68 million semi-annual LD-203 reports of the
political contributions lobbyists and their firms made.

- Source: the [Lobbying Disclosure REST API](https://lda.gov/api/redoc/v1/) at `lda.gov`,
  Senate Office of Public Records
- License: **public domain** — records the Secretary of the Senate is required by law to make
  public, a work of the US Government. The API's
  [terms](https://lda.gov/api/tos/) ask for a citation: data retrieved from LDA.gov (the date is
  `fetched_at` on every row), and "Senate Office of Public Records cannot vouch for the data or
  analyses derived from these data after the data have been retrieved from LDA.gov."
- Updates: daily; the current and previous month are read again every day

## Tables

| Table | Rows | Description |
|---|---|---|
| `senate_lda_filings` | 2,004,765 (API, 2026-11-28) | one per filing: registrant, client, period, income or expenses |
| `senate_lda_activities` | ~3.5 M (est.) | one per lobbying activity: issue code, the specific issues, agencies contacted |
| `senate_lda_activity_lobbyists` | ~8 M (est.) | one per lobbyist per activity, with covered positions |
| `senate_lda_foreign_entities` | — | foreign owners and controllers of clients |
| `senate_lda_affiliated_organizations` | — | organisations funding and directing the lobbying |
| `senate_lda_conviction_disclosures` | — | disclosed criminal convictions of lobbyists |
| `senate_lda_contributions` | 676,985 (API, 2026-11-28) | one per LD-203 report |
| `senate_lda_contribution_items` | — | one per contribution: payee, honoree, amount, date |
| `senate_lda_units` | 674 | the crawl's ledger: one row per endpoint per month of posting |

Everything joins on `filing_uuid`; the activity tables also on `activity_index`.

The tables are **ReplacingMergeTree**: the loader reads recent months again every day, and a
filing it has seen before is replaced rather than added. Use `FINAL`, or count
`uniqExact(filing_uuid)`, when the exact number matters.

## What is in it

Anyone paid to lobby Congress or the executive branch, above small thresholds, has to register
(LD-1) and report every quarter (LD-2; half-yearly until 2008): the client, the money, the general
issue areas, the specific issues (bill numbers live here), the houses and agencies contacted, and
the lobbyists, each with any "covered position" they held in government in the previous twenty
years. Since 2008 every registrant and lobbyist also reports political contributions twice a year
(LD-203).

```sql
SELECT client_name, sum(amount) AS reported
FROM
(
    -- the last version of each quarterly report: an amendment restates the original
    SELECT registrant_id, client_id, filing_period,
           argMax(coalesce(income, expenses), dt_posted) AS amount, any(client_name) AS client_name
    FROM datasets.senate_lda_filings FINAL
    WHERE filing_year = 2025 AND filing_type NOT IN ('RR', 'RA')
    GROUP BY registrant_id, client_id, filing_period
)
GROUP BY client_name ORDER BY reported DESC LIMIT 10
```

Firms lobbying for clients report the `income` they received from each; organisations lobbying for
themselves report their total `expenses`. A NULL amount means under the reporting threshold, not
nothing.

## Caveats

- **Amendments are filings.** A quarter that was amended appears twice — the report (`Q1`) and its
  amendment (`1A`) — and summing both double counts. Keep the last by `dt_posted` per registrant,
  client and period, as above.
- **Government entities before 2021-02-14 are per filing**, not per activity: the Senate's legacy
  data does not break them down, so the same list repeats on every activity of an older filing.
- **Names are as filed.** The same lobbyist has one `lobbyist_id` across filings, but the same
  company hiring two firms is two `client_id`s, and contribution honorees are free text.
- **Some legacy dates are absurd.** 31 filings were posted "before 1999", most on 1940-02-21 and
  one on 1905-06-24; they are kept as the API gives them.
- **Registrants, clients and lobbyists** are not separate tables: each filing carries its
  registrant and client as the API embeds them, and each activity its lobbyists.

## How the load works

There is no bulk download. The Senate's old quarterly XML archives (soprweb.senate.gov) are gone,
`lda.senate.gov` was retired on 2026-07-31 in favour of `lda.gov` (it now answers everything with a
maintenance page), and the House's disclosure site sends people to the same `lda.gov`. So the
loader reads the API: 25 records a page, at 15 requests a minute anonymously or 120 with a free
API key (`LDA_API_KEY` in `config.env`; [register](https://lda.gov/api/register/)). The whole
record is about 107,000 pages — **five days anonymously, fifteen hours with a key**.

The unit of work is one endpoint (filings or contributions) for one month of `dt_posted`; the
API's date filters are half-open, so months partition the record exactly, with two more units for
the few rows posted before 1999 and any posted in the future. A month's pages are saved as they
arrive, so an interrupted month resumes where it stopped; when it is complete the loader checks
that the pages hold exactly the API's count of distinct filings, flattens the nested JSON into the
eight tables (every value as a string, converted explicitly), inserts them, checks each insert's
row count against what it flattened, and records the month in `senate_lda_units`. A crash between
the inserts and the ledger costs a repeated month, which the Replacing engine absorbs.

The update re-reads the current and the previous month every day and, once a week, asks for every
month's count and re-reads any month whose count has moved. The API's throttle (HTTP 429) is
waited out as its `Retry-After` asks; a refusal (403), a bad key (401), or ten failures in a row
stop the run.
