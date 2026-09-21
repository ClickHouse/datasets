# Tennis

Every professional tennis match Tennis My Life has a record of: the ATP tour since 1967, the WTA
since 1990, the Challenger tour, ATP qualifying draws, and the amateur era before them — which
reaches back to the first Wimbledon, in July 1877. Half a million matches, with the serve-by-serve
statistics for the ones played since anybody was counting.

The database is rebuilt daily from the source, and matches from tournaments currently being played
appear within the hour of finishing.

- Source: <https://stats.tennismylife.org/tennis-match-database> (`/api/data-files` lists them;
  the CSVs are at `/data/`)
- Licence: MIT, by Tennis My Life
- Updates: daily, rebuilt in full — which also picks up the corrections the source makes to matches
  already played

## Tables

| Table | Rows | What one row is |
|---|---|---|
| [`tennis_matches`](tennis_matches.sql) | ~500 k | one match, from the winner's side |
| [`tennis_players`](tennis_players.sql) | ~13 k | one player: birth date, height, hand, where they are from |
| [`tennis_rankings`](tennis_rankings.sql) | grows | one player's place in one published ATP ranking |

## One row is one match, from the winner's side

That is the convention of this data and of tennis analytics generally, and it is the thing to get
used to first: there is no home and away, there is `winner_*` and `loser_*`. A player's record is
therefore two aggregates over the same table:

```sql
SELECT
    countIf(winner_name = 'Martina Navratilova') AS wins,
    countIf(loser_name = 'Martina Navratilova') AS losses
FROM tennis_matches WHERE tour = 'wta';
```

`tour` says which set of files a match came from: `atp`, `wta`, `challenger`, `atp_quali` or
`amateur`. `live = 1` marks a match from a tournament still in progress — those arrive in separate
files upstream and move into the yearly ones when the tournament ends, so they are never both.

Other things worth knowing before the first query:

- **`tourney_date` is when the tournament started**, not when the match was played. A first round
  and a final two weeks later carry the same date.
- **It is a `Date32`.** The amateur records begin in 1877, and a plain `Date` starts at 1970 and
  silently clamps everything before it to the same day.
- **Zero means absent**, not zero: an unseeded player has `winner_seed = 0`, a match nobody timed
  has `minutes = 0`, a player whose height was never recorded has `winner_ht = 0`. The serve
  statistics are zero throughout the older matches for the same reason — `w_svpt > 0` is the test
  for "this match has statistics", and about half of the table does.
- **Player ids are strings.** The ATP uses alphanumeric codes (`CD85`), the WTA numeric ones.

## Loading it

```bash
./tennis/populate/run.sh     # the lot, a few minutes
```

118 MB in a few hundred CSVs, read straight from the source over HTTPS by ClickHouse and rebuilt
through a staging table, so readers never see it half-loaded. Every run replaces everything, which
is the simplest thing that stays correct when the source revises a match.

The rankings are the exception. Upstream keeps only the most recent ranking file and replaces it, so
that table is appended to rather than rebuilt: each snapshot it has seen stays, and the history is
one this copy accumulates rather than one the source publishes.

## Attach

```sql
-- the whole collection (see the top-level README for the disk configuration)
ATTACH DATABASE datasets UUID 'e053c139-f7b8-4c82-acb7-6b259c5b19e8' ENGINE = Atomic
SETTINGS disk = 'datasets', lazy_load_tables = true;
```

or a single table with `./attach.sh table tennis_matches`.

## Example queries

See [`queries/`](queries/).
