# nflverse — every NFL play since 1999, with expected points added

**1,300,975 plays** — every play of every NFL game since 1999, with the situation it happened
in and the two modelled numbers that made nflfastR well known: expected points added, and win
probability before the snap.

- Source: [nflverse-data](https://github.com/nflverse/nflverse-data) releases, one Parquet file
  per season under the `pbp` tag — 13–20 MB each, 467 MB in total
- Coverage: **1999 to the current season**, regular season and playoffs
- Updates: weekly, Wednesdays — nflverse rewrites the current season's file after each week
- License: **CC BY 4.0**

## Tables

| Table | Rows | Description |
|---|---|---|
| `nflverse_plays` | 1,300,975 | one play: who had the ball, where, what happened, what it was worth |

## epa and wp are a model, not a measurement

`epa` is expected points added — the change in the drive's expected points, so a positive
number is a play that helped. `wp` is win probability before the snap. Both come out of
nflverse's own model rather than from anything the league publishes, and both are **null on
the plays where the model does not apply**: timeouts, the end of a quarter, a penalty with no
snap. Filter them out rather than treating a null as zero.

## Forty columns of 372

The source file carries 372 columns. Most of them are the model's own inputs and intermediate
terms, half a dozen spellings of every player identifier, and one column per probability it
emits. The forty here are the play, the situation it happened in, and what came of it. To add
one, name it in `WANT` in [`populate/select.sql`](populate/select.sql) and in the table.

The SELECT lives under `populate/` rather than beside the table definition because
`create_tables` runs every `*.sql` in a dataset's own directory and would try to execute it.

## A season is the unit, and the current one is rewritten

A finished season's file never changes, so a season already loaded is skipped. The current one
is rewritten by nflverse after every week, so the update reloads it — replacing that season's
rows rather than appending, which is what stops a mid-season re-run from doubling it.

The current season is partial by definition: 21,347 plays so far in 2026 against 49,492 for the
whole of 2024.

## See also

- [`f1db`](../f1db/), [`cricsheet`](../cricsheet/), [`soccer`](../soccer/), [`tennis`](../tennis/)
