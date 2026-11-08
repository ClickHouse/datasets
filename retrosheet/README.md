# Baseball — the play-by-play record of the major leagues, reconstructed by Retrosheet

The play-by-play record of major-league baseball, as reconstructed by
[Retrosheet](https://www.retrosheet.org/) from scorecards, newspapers and the leagues' own
files: 235,607 games from 1871 to last October, and 18.3 million individual plays.

> The information used here was obtained free of charge from and is copyrighted by Retrosheet.
> Interested parties may contact Retrosheet at "www.retrosheet.org".

- Source: [`alldata.zip`](https://www.retrosheet.org/downloads/alldata.zip) — 345 MB, 8,521
  files, 2.2 GB unpacked
- Coverage: **1871 to the season just finished**; play-by-play from 1901, patchy until 1912 and
  effectively complete from 1920
- Updates: monthly, though Retrosheet publishes only a few times a year
- License: free to redistribute, sell or build on, with the notice above reproduced

## Tables

| Table | Rows | Description |
|---|---|---|
| `retrosheet_games` | 235,607 | one game: score, line score, team totals, umpires, managers, both starting lineups |
| `retrosheet_plays` | 18,263,487 | one plate appearance or baserunning event, in Retrosheet's event notation |
| `retrosheet_people` | 27,049 | everyone who played, managed, coached or umpired, with their dates |
| `retrosheet_ejections` | 19,780 | who was thrown out, by whom, in what inning, for what |
| `retrosheet_parks` | 672 | every ballpark a covered game was played in |
| `retrosheet_teams` | 293 | every franchise, with the three-letter code the other tables use |

## The event string is not decoded

`retrosheet_plays.event` holds what the transcriber wrote, verbatim:

```
7/F7LD          a line-drive fly out to left
64(1)3/GDP      a 6-4-3 double play, the runner from first forced
HR/F78XD.1-H    a home run to the left-centre gap, the runner on first scoring
K+SB2           a strikeout, and a stolen base on the same pitch
```

It is a real grammar — about thirty pages of it — and the program that parses all of it is
Chadwick's [`cwevent`](https://chadwick.sourceforge.net/). What is here instead is
`event_type`, a classification of the **first token only**, which is the batter's result.

That distinction matters for the four events that can happen *to a runner during someone
else's plate appearance*. `K+SB2` is one play; its `event_type` is `strikeout`, and the stolen
base is not counted. Across 1970–2025 that loses 10% of steals, 25% of caught stealings, 7% of
wild pitches and 10% of passed balls. Count them in the string instead, which agrees with the
game logs exactly:

```sql
SELECT sum(countSubstrings(splitByChar('.', event)[1], 'SB'))   -- 158,578, to the unit
FROM retrosheet_plays
```

Everything a batter can do is safe to take from `event_type`. Over the same 56 seasons it
matches the independently-recorded game-log totals to within two events out of 1.6 million
strikeouts, 1.5 million singles and 741,311 walks.

## Two sources, one game

The archive describes the same game up to three times: as a game log line, as an event file,
and as a box score. Each table here has one chosen source, because mixing them double-counts.

`retrosheet_games` comes from the game logs, which are the only part of the archive carrying
the **final score**. `retrosheet_plays` comes from the event files. The `boxes/` directory is
not loaded at all: its files hold no `play` records, only the box score, and every game in
them that matters is already described elsewhere.

The two do not cover quite the same games. The game logs omit the Negro Leagues, so about
2,200 Negro League games have play-by-play and no row in `retrosheet_games` — join with
`LEFT JOIN` if you want them, `INNER JOIN` if you want scores. Conversely most of the
nineteenth century has a game log and no plays.

## Team codes are reused

`BOS` is the Red Sox now and was the Braves until 1952; `NY1` is the Giants and `NYA` the
Yankees. `retrosheet_teams` gives `first_year` and `last_year` for each, and joining on the
code without the year will silently merge two franchises.

## A few things that look like errors

- `attendance`, `temp`, `windspeed` and `duration_minutes` are `-1` where the game log has no
  value, which for the nineteenth century is most of the time.
- `outs` is 51, not 54, when the home team won and did not bat in the ninth.
- Twenty games between 1920 and 1954 have putouts that do not add up to the outs. These are
  genuine contradictions in the original box scores; Retrosheet ships a `discrepancies/`
  directory about them.
- `gw_rbi_batter_id` is set only for 1980–1988, which is as long as the game-winning RBI was
  an official statistic.
- `balls_strikes` is `??` and `pitches` is empty for the many older games transcribed from a
  box score rather than a pitch-by-pitch scorecard.

## See also

- [`f1db`](../f1db/) — the other sport with a complete century of results
- [`cricsheet`](../cricsheet/) — ball-by-ball, which is the same idea with a different grammar
