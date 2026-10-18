# Reverse Beacon Network — who was on the air, heard by whom, since 2009

A network of automated receivers that listen across a whole amateur band at once, decode every CW,
RTTY or PSK signal they hear, and report the callsign. One row is a real station calling CQ and a
real receiver somewhere else hearing it.

- Source: <https://data.reversebeacon.net/rbn_history/> — one zip per day
- Coverage: **2009-02-21 00:00:02 to 2026-10-15 23:59:59**, 6,431 daily files, 22.42 GiB compressed
- Updates: daily
- License: not stated. The archive is served openly and anonymously and has been the basis of
  propagation research and contest analysis for fifteen years; RBN asks that the network be
  credited.

## Tables

| Table | Rows | Description |
|---|---|---|
| `rbn_spots` | **2,329,849,024** | one decode: this station was heard by that skimmer, then, at that SNR |
| `rbn_files` | 213 | the load ledger, one row per month, naming the days loaded |

19.03 GiB on disk at 8.77 bytes a row — smaller than the 22.42 GiB of compressed source it came
from, because a zip of CSV repeats every callsign and continent code in full on every line.

## What makes it different from WSPR

[`wspr`](../wspr/) measures a *designed* beacon path: a station transmits specifically so that it
can be heard, on a schedule, at a known power. RBN measures what people actually did. Nobody
transmits for the benefit of the skimmers; they are calling CQ because they want a contact, and the
network happens to be listening.

The consequence is that RBN has a *calendar*. Contest weekends are visible in the raw row count as
step changes several times a normal day's traffic, and so are the quiet weeks between them. The two
datasets answer different halves of the same question: WSPR says what the ionosphere could do, RBN
says what was done with it.

```sql
-- The contest calendar, found in the data rather than looked up.
SELECT toDate(time) AS day, count() AS spots, uniqExact(tx_call) AS stations
FROM datasets.rbn_spots
WHERE time >= '2024-01-01' AND time < '2025-01-01'
GROUP BY day ORDER BY spots DESC LIMIT 10;
```

More in [`queries/`](queries/): contest weekends, who heard one station during one, how fast people
send CW year by year, and a transatlantic opening hour by hour.

## A spot is not a contact

The skimmer heard a callsign. Whether anybody answered is not in this data. And the *same*
transmission is reported independently by every skimmer that decoded it — that redundancy is the
whole point of the network, and it means `count()` measures how widely a signal was heard, not how
many times it was sent. A station calling CQ once into a good opening can produce fifty rows.

There are also no coordinates and no distances: RBN publishes the DXCC prefix and continent of each
end and nothing finer. [`fcc_amateur`](../fcc_amateur/) resolves the US callsigns to a state.

## Two file layouts

The archive changed shape at the start of 2011, exactly on the year boundary — 2010-12-31 has the
old one and 2011-01-01 the new:

| | 2009-02-21 … 2010-12-31 | 2011-01-01 … today |
|---|---|---|
| fields | 11 | 13 |
| header | none | `callsign,de_pfx,de_cont,…` |
| timestamps | sometimes `2009-02-25 00:00:23+00` | `2024-01-15 23:59:59` |
| added | — | `speed`, `tx_mode` |

`tx_mode` has had more values than a recent day suggests: RBN labelled phase-shift keying `BPSK`
and `QPSK` through 2012-2013 before settling on `PSK31` and `PSK63`, and there are four rows of
`OTHER`. The full set is `CW`, `RTTY`, `BPSK`, `QPSK`, `PSK31`, `PSK63`, `FM`, `OTHER` and `''`.

The first eleven fields are identical in both, so the loader branches only on the two that were
added. For the older era `tx_mode` is `''` and `speed_wpm` is `0`. Those years were CW skimmers and
nothing else, but the file did not say so and the loader does not pretend it did — the monitor
asserts that the empty mode never appears after 2011.

## Three row counts, and one of them is not ours

Most daily files end with a footer line — `(402741 rows)` — written by whatever generates them. So
the source states how many rows it sent, the ledger states how many we inserted, and the table
states how many are there. All three agreeing is a much stronger claim than any two, and the
monitor checks it. January 2024: 22,997,299 rows claimed, 22,997,299 inserted.

The footer arrived part way through **June 2010**: before it there is none at all, June 2010 has it
on some days and not others, and from July 2010 every month agrees to the row. So the monitor makes
the exact claim only from July 2010 and an inequality before it.

June 2010 is also missing two days — 2010-06-12 and 2010-06-14 are not in the archive. RBN has
genuine gaps where the collector was down, which is why the loader treats a 404 as "not published"
rather than as an error.

## Access

Two traps, both of which look exactly like the data not being there:

- **The directory listing returns 403; the files return 200.** There is nothing to enumerate, so
  the loader generates dates from 2009-02-21 forward and treats a 404 as "not published". RBN has
  genuine gaps where the collector was down.
- **Both return 403 without a browser `User-Agent`.** The default curl agent is refused on the
  files too.

```
RBN_JOBS=3 rbn/populate/run.sh       # all 213 months, oldest first
RBN_ONLY=202401 rbn/populate/run.sh  # one month
```

A month of daily files is the unit of work: a day is ~400,000 rows and 6,400 inserts of that size
would spend most of their time on round trips. A failed month is undone by `drop_parts_of`, which
removes the parts that insert wrote by name — each daily file was checked to hold only its own day,
and the monitor asserts that the months in the table are exactly the months the ledger loaded.
