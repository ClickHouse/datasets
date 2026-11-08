# Cricsheet — ball by ball for 23,216 cricket matches, transcribed by volunteers

Ball-by-ball data for 23,216 cricket matches — **11,732,822 deliveries**, every one with the
batter, the bowler, the runs and the wicket if there was one. Transcribed from scorecards by
volunteers since 2009, and the only complete open archive of its kind for any sport.

- Source: [cricsheet.org](https://cricsheet.org/downloads/) — `all_json.zip`, 149 MB, 4 GB unpacked
- Coverage: men's and women's internationals, and the major domestic T20 competitions
- Updates: daily — cricsheet publishes continuously
- License: **Open Data Commons Attribution** for the data (CC BY 4.0 for the XML form)

## Tables

| Table | Rows | Description |
|---|---|---|
| `cricsheet_matches` | 23,216 | one match: teams, venue, toss, result |
| `cricsheet_deliveries` | 11,732,822 | one ball: batter, bowler, runs, extras, wicket |

By format: T20 14,425 matches, ODI 3,237, MDM 2,242 (women's multi-day), ODM 2,094 (women's
one-day), Test 923, IT20 320.

## A delivery is not a ball faced

A wide or a no-ball is re-bowled, so `over` and `ball` repeat within an over and the row count
is everything that was *bowled*, not the legal count. Usually that is what you want. When it is
not:

```sql
WHERE extra_wides = 0 AND extra_noballs = 0     -- legal deliveries only
```

`balls_per_over` in `cricsheet_matches` is 6 for all but a handful of old matches played with
eight-ball overs, and it is the legal count per over, not the number of rows.

## The match id is the file name

Cricsheet numbers its files from its own database and that number is the only identifier a
match has — nothing inside the JSON names it. So `match_id` is the file number, and it is
stable across releases.

## What is empty, and when

`winner` is empty for a tie, a draw or a no-result, and `result` says which. `won_by_runs` and
`won_by_wickets` are `-1` rather than null when the match was not won that way — a side either
wins by runs or by wickets, never both. `win_method` is `D/L` or `VJD` where rain moved the
target.

`wicket_kind` is empty on the 99.5% of deliveries that did not take one.

## Replaced whole, every day

There is no incremental form and no need for one: the archive converts in under a minute, so
every run rebuilds both tables. That is also how a corrected scorecard — and they correct them —
reaches us.

## See also

- [`tennis`](../tennis/), [`f1db`](../f1db/) — the other sports here
