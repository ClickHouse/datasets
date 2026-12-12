# Open sport datasets we don't have yet

A survey, probed on 2026-11-06. Every endpoint below was fetched anonymously from this machine;
sizes, match counts and row counts are measured, not quoted from documentation. Anything listed
as open returned `200` without credentials.

What the collection already holds: [`tennis`](../tennis/) and nothing else. 522,489 matches in
34 MB — every professional match since the first Wimbledon, but 34 MB.

**The headline finding is awkward.** Ball-by-ball and event-level data for the big team sports is
a commercial product, and the two largest open releases are both licensed against us. Of the
sports named, only cricket has a complete open ball-by-ball archive. The one genuinely enormous
open dataset in this space is chess.

## Tier 1 — large, open, republishable

### Chess: the Lichess database

The largest open dataset of recorded human competition there is, by a wide margin, and the only
candidate here at the scale this collection calls substantial.

| | |
|---|---|
| root | `https://database.lichess.org/standard/lichess_db_standard_rated_YYYY-MM.pgn.zst` |
| coverage | 2013-01 to 2026-10, 166 monthly files |
| size | **2.63 TB** compressed (`.zst`), one month of 2025 is 32.9 GB on its own |
| games | **8,315,708,510** |
| variants | antichess, crazyhouse, atomic and horde add 106 M games and 20 GB |
| per game | the PGN headers carry both ratings, the opening ECO, the time control, the termination and the result; about 6% also carry Stockfish evaluations per move |
| license | **CC0** — stated on the index page |
| access | plain HTTPS, one file per month, no account |

Exploded to one row per move this is on the order of a hundred billion rows, which puts it in
the same bracket as `wikistat` and `github_events`. Loadable incrementally a month at a time,
which is the shape the collection already uses for anything this size.

### Cricket: Cricsheet

The complete open ball-by-ball archive, and the answer for cricket specifically.

| | |
|---|---|
| root | `https://cricsheet.org/downloads/all_json.zip` |
| size | 149 MB zipped, **4.04 GB** of JSON |
| matches | **23,241** — T20 14,425, ODI 3,237, MDM 2,242, ODM 2,094, Test 923, IT20 320 |
| deliveries | **11,739,488**, counted by parsing every match |
| per delivery | batter, bowler, non-striker, runs off bat, extras and their kind, wickets and the fielders involved, and the review if there was one |
| license | **Open Data Commons Attribution License** for the data (CC BY 4.0 for the XML form) |

Small in bytes and complete in content: every men's and women's international and the major
domestic T20 competitions, as far back as the scorecards allow.

### Baseball: Retrosheet

| | |
|---|---|
| root | `https://www.retrosheet.org/downloads/alldata.zip` |
| size | **345 MB** zipped |
| coverage | play-by-play from 1871 |
| license | unusually explicit, and unusually permissive: recipients are "free to make any desired use of the information, including (but not limited to) selling it", against one attribution requirement |

## Tier 2 — open and republishable, but small

| source | sport | measured | license |
|---|---|---|---|
| [nflverse](https://github.com/nflverse/nflverse-data) | American football | **467 MB** of Parquet, play-by-play 1999–2024 | CC BY 4.0 |
| [Pappalardo et al.](https://figshare.com/collections/_/4415000) | soccer | 77.3 MB, ~3.25 M events over 1,941 matches — the big-five leagues 2017/18, Euro 2016, World Cup 2018 | CC BY 4.0 |
| [f1db](https://github.com/f1db/f1db) | motorsport | 4.5 MB of CSV: every race, result, driver and constructor since 1950 | CC BY 4.0 |

All three are worth having and none of them is big. The soccer one is the only open event-level
release of top-flight matches that permits commercial use, and it is one season of five leagues.

## Blocked on license

| source | sport | why not |
|---|---|---|
| **OpenF1** | motorsport | The one substantial motorsport dataset. Car telemetry at ~3.7 Hz: **18,026 samples for a single driver in a single session**, which across ~20 drivers and four sessions a weekend is upwards of 100 M rows for the 2023–2026 seasons, plus positional data at the same rate. Licensed **CC BY-NC-SA 4.0** — non-commercial, the same blocker as GADM. |
| **StatsBomb Open Data** | soccer | The best-known free event data. Its license is a five-page PDF whose clause 1.2.2 forbids the user to "commercially exploit the data or any analysis derived from the use of" it. Not republishable here. |

## Looked at and set aside

- **NHL** (`api-web.nhle.com`) — play-by-play is live: 323 events in one 2024 game, so roughly
  8 M events over twenty seasons. But it is an undocumented API with no bulk download and no
  stated license, and `nhl.com/robots.txt` allowing crawling is not a data license.
- **SoccerNet** — hundreds of hours of broadcast video. Large, and not a thing to put in columns.
- **Sports-Reference / Transfermarkt** — the obvious comprehensive sources, both prohibit
  automated collection in their terms. The Kaggle mirrors of them inherit the problem rather than fix it.
- **Statcast / Baseball Savant** — pitch-level MLB tracking, but roughly 700 k pitches a season,
  so single-digit millions of rows, and the bulk endpoint is rate-limited per query window.
- **Chess.com** — comparable in size to Lichess, but per-player API only, no bulk download.

## If one thing is added

Lichess, for size, and cricsheet, for being the only complete open ball-by-ball archive of a
sport anyone asked about. The rest together are under a gigabyte.
