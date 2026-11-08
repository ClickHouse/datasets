# Lichess — every rated game played since 2013, around eight billion of them

Every rated game played on [lichess.org](https://lichess.org) since January 2013 — around
eight billion of them — with the moves, both players' clocks after every move, and Stockfish's
evaluation wherever somebody asked for an analysis.

This is not a sample. Lichess publishes the whole site, month by month, under CC0, and this is
all of it.

- Source: [database.lichess.org](https://database.lichess.org/), the monthly
  `lichess_db_standard_rated_YYYY-MM.pgn.zst` files — 165 of them, 2.6 TB compressed
- Coverage: **January 2013 to last month**, every rated standard game
- Updates: monthly, on the 8th — lichess publishes a few days after the month ends
- License: **CC0**, no conditions

## Tables

| Table | Rows | Description |
|---|---|---|
| `lichess_games` | ~8 billion | one game: players, ratings, opening, result, moves, clocks, evaluations |

## The moves are three arrays, not a PGN string

`moves` is clean SAN, one token a ply, so `length(moves)` is the length of the game and
`moves[1]` is White's first move. `clocks` is the clock reading after each ply in seconds, and
is either empty or exactly as long as `moves`. `evals` is centipawns from White's point of
view, present for about a tenth of games.

**Neither is in the early years.** Lichess added clock times and evaluations to the export
well after 2013 — the 2013 months carry no clocks at all and analysis for 0.4% of games — so
any question about time trouble or blunder rates has a start date, and it is not the start of
the archive. `01_what_is_loaded.sql` reports the coverage by year; read it before drawing a
trend through the whole record.

```sql
SELECT moves[1] AS first_move, count()
FROM lichess_games GROUP BY first_move ORDER BY 2 DESC LIMIT 5
```

Splitting them up is not only tidier. In a modern lichess game nearly 70% of the PGN bytes are
the `{ [%clk 0:02:00] }` comment repeated after every move; as an array of integers under
`T64, ZSTD(9)` the same information takes a quarter of the space, and you can ask how long
somebody thought before blundering, which you cannot ask of a comment.

Two small losses are worth knowing about. The annotation glyphs lichess adds to analysed moves
(`Nf3?!`, `Bd6??`) are stripped, so that a move is one token however it was played — `evals`
says the same thing with a number. And the `evals` array can be one shorter than `moves`,
because the final position is not evaluated.

## A mate is 30000 minus the distance

`evals` is an `Int16` of centipawns, clamped to a hundred pawns either way. A forced mate is
not a score, so it is encoded as `30000 - n` for mate in `n`, signed for whoever delivers it:
mate in 3 for White is `29997`, for Black `-29997`. Sorting on the column therefore puts
"mate" above any ordinary advantage, which is what you want, but averaging it does not mean
anything. Filter with `abs(e) < 10000` before you take a mean.

## Dates are when the game started; files are grouped by when it ended

Lichess files a game under the month it finished in, and the PGN records when it began, so a
month's file legitimately opens with a few games from the previous one — 135 of January 2013's
121,332 started on the evening of 31 December. A correspondence game can start a year before
it ends. `started_at` is always the start.

## Swiss events drop the word "Rated"

The `Event` tag reads `Rated Blitz tournament …` for an arena and `Blitz swiss …` for a swiss,
with no `Rated` on the second even though the game is rated and the file is the rated export.
`speed`, `rated`, `tournament_kind` and `tournament_id` are parsed with that in mind; read
those rather than reconstructing them.

## The backfill is slow on purpose

Lichess's file server gives this host about 800 KB/s on a connection and refuses more than
about five, so the whole archive is roughly a week of downloading. The loader takes one month
at a time, prefetching the next while it parses the current, and resumes at the month after
the last one loaded — so it can be stopped and restarted freely. Running more at once would
not be faster, because the limit is at their end, and it would be rude to a free service that
is giving away its entire database.

The torrents lichess also publishes were measured at 1.1 MB/s with two seeders, slower than
their own HTTP, so this uses HTTP.

## See also

- [`cricsheet`](../cricsheet/) — ball by ball, the same idea with a different notation
