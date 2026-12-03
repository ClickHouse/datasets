# icews — machine-coded political events from the news, 1995-2024: ICEWS and POLECAT

Who did what to whom, where and when, as read out of news stories by machine: the full ICEWS
record (20.4 million events, 1995-01-01 to 2023-04-10) and its successor POLECAT (2.2 million
events, 2018 to mid 2024), both from Harvard Dataverse.

- Sources: [ICEWS Coded Event Data](https://doi.org/10.7910/DVN/28075) and
  [POLECAT Weekly Data](https://doi.org/10.7910/DVN/AJGVIT), Harvard Dataverse
- Licenses - **they differ**, and both are in [LICENSE-icews.txt](LICENSE-icews.txt) verbatim:
  - **ICEWS is not openly licensed.** Its record says the materials are subject to copyright
    protection, may only be used and copied for research and educational purposes, and may not
    be used or copied for any commercial purposes; © 2015 Lockheed Martin Corporation and
    BBN-Raytheon, all rights reserved. It is redistributed here under exactly those terms: for
    research and education, not for commercial use.
  - **POLECAT is CC0 1.0.**
- Access: neither record has a guestbook or terms to accept; the Dataverse access API serves
  every file anonymously.
- Updates: both are frozen. ICEWS ended with the week of 2023-04-09 (the programme moved to
  POLECAT); POLECAT's record has not changed since 2024-08-16 and its 2024 file ends mid-year. A
  monthly check rebuilds a table only if its Dataverse record gains a version.

## Tables

| Table | Rows | Description |
|---|---|---|
| `icews_events` | 20,391,784 | ICEWS events, CAMEO-coded, 1995-01-01 to 2023-04-10 |
| `polecat_events` | 2,231,762 | POLECAT events, PLOVER-coded, 2018 to 2024 |
| `icews_files` | 50 per build | the Dataverse files each build read, with row and repeat counts |

## What an event is

A coder reads a news story sentence by sentence and emits an event when one actor does something
to another: a government "accuses" a neighbour, police "arrest" protesters, two ministers "sign a
formal agreement". ICEWS types the action with a CAMEO code (20 roots from 01 "make public
statement" to 20 "use unconventional mass violence") and scores it on the Goldstein scale, -10
most hostile to +10 most cooperative. POLECAT uses PLOVER's 16 event types (ACCUSE, COERCE,
ASSAULT, AGREE, ...) with modes and contexts.

These are coded reports, not verified facts. One real event reported by fifty outlets can be fifty
events; coverage follows the news sources the programmes licensed, which changed over time; and
the coders make mistakes a human would not. Trends within one dataset are meaningful with care;
counts across the two are not comparable ([queries/04](queries/04_protests_by_year.sql)).

```sql
SELECT toStartOfMonth(event_date) AS month, count() AS events, round(avg(intensity), 2) AS goldstein
FROM datasets.icews_events
WHERE source_country = 'Russian Federation' AND target_country = 'Ukraine' AND event_date >= '2021-06-01'
GROUP BY month ORDER BY month
```

## How the load works

Both datasets are small enough to rebuild whole: each table is staged with one insert per
Dataverse file, read in place (a zip member through `file('x.zip :: y.tab')`), and swapped in
only if every file's staged rows equal what Python counted in that file.

What the ICEWS files do that the loader handles:

- **Five shapes of file**: yearly `.tab.zip` (1995-2013), bare `.tab` (2014-2016, 2018-2019;
  2015 and 2016 were ingested by Dataverse and are fetched as the original upload, whose MD5
  matches the record), `Events.2017.20201119.zip`, yearly zips for 2020-2022, and fifteen weekly
  zips for 2023. 2017, 2020-2022 and the first 2023 file have CRLF line ends, 2017 a byte-order
  mark.
- **A zip inside a zip**: `20230212-icews-events.zip` also holds `20230226-icews-events.tab
  (2).zip`, another copy of the 20230212 file. Only `.tab` members are read.
- **2017 writes `NULL`** for empty fields; it is read as empty.
- **CAMEO codes lost their leading zero** in 2020-2022 and the first 2023 file (`10` for `010`,
  `211` for `0211`). They are restored by rule and checked: every restored code is one the
  zero-padded years use.
- **Event ids are not unique across files.** The 2014 file, released in 2016, reuses 145,312
  ids of the 2007, 2009 and 2013 files for different events; both are kept, and `(source_file,
  event_id)` is the key. Within a file ids are unique, except that 2021 and 2022 repeat 5,789
  and 7,946 rows exactly - every field equal - and those are loaded once.

POLECAT's files are plain TSV with `None` for empty values, read as ''. Its 2018 file repeats 3
rows exactly; those are loaded once too.

Not loaded: the ICEWS dictionaries, aggregations and "ground truth" sets (separate Dataverse
records, not events), and the PDFs and change log in the event record.
