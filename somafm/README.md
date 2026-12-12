# SomaFM — nine days of playlists, every channel

101,299 songs played on SomaFM's 37 channels from 26 August to 3 September 2023, with the time
each started, its artist, title and album, plus a description of every channel. Collected by
[inktrap's soma-songs](https://github.com/inktrap/soma-songs) collector and published as
[somafm-json](https://github.com/inktrap/somafm-json).

- Source: `music.json` and `meta.json` at somafm-json's last commit,
  [`65493c7`](https://github.com/inktrap/somafm-json/tree/65493c773b9d5bf31adcce66335b0d81261f4e14)
  — 42 MB of JSON
- Coverage: about 04:00 PDT on 2023-08-26 to midnight on 2023-09-03, every channel SomaFM had
  then; nothing before or after
- Updates: none — the source is frozen (see [`update/README.md`](update/README.md))
- License: **MIT** — see [`LICENSE`](LICENSE)

## Tables

| Table | Rows | Description |
|---|---|---|
| `somafm_plays` | 101,299 | one song played on one channel |
| `somafm_channels` | 37 | the channels: name, genre, DJ, stream playlists, listeners at the time |

## Why only nine days

SomaFM shows only the last twenty or so songs on each channel and keeps no archive, so a play
history exists only where someone saved it as it went by. This is the one public copy found: a
listener's collector read every channel's recent-songs page every half hour or so for nine days in
2023 and then stopped. The Wayback Machine has a few captures a year of single channels' pages,
an hour and a half each — too sparse to add.

The collection does not poll SomaFM itself: its `robots.txt` disallows automated reads of the
song lists (`/*/songhistory.html`, `/*.json`, `/*.xml`, and all of `api.somafm.com`).

## Gaps inside the window

Every channel is missing about eleven hours from 2023-08-31 23:59 PDT, when the collector was down
— 1 September has 7,073 plays against ~12,200 on the other full days. The 45 other silences over
half an hour, none longer than 80 minutes, are on Drone Zone, Mission Control and n5MD, which
play long pieces. `live` is SomaFM's special-event channel; that week it carried DEF CON 31, and
it logs one row per DJ set rather than per song.

## Things to know

- `played_at` is stored in San Francisco time (`America/Los_Angeles`), which is what the source
  gives, with a `-07:00` offset on every value. `toHour(played_at)` is the station's hour.
- There are no durations. The gap to the next play on the same channel is a fair proxy outside
  the gaps above — see [`queries/04_track_lengths.sql`](queries/04_track_lengths.sql).
- Names are as SomaFM types them. `album` is empty on 8,126 plays and says `(single)`,
  `(Single)` or `[Single]` on about 5,900 more.
- Rotation varies widely: Groove Salad played 2,239 different songs in 2,395 plays, while
  Illinois Street Lounge played 742 songs 4,494 times.
- `artist_link` and `album_link` are SomaFM's "buy" links: mostly its own `multibuy.cgi` redirect
  to Amazon, and the label's page on label channels such as n5MD and Synphaera. Seven Inch Soul
  has no `album_link`.
- `somafm_channels` is SomaFM's `channels.json` as it was then: `listeners` and `last_playing`
  are one moment's values, and channels added since (`dz2`, `groovesalad2`, ...) are not there.

## How it is loaded

[`convert.py`](convert.py) turns the two JSON documents into rows; a key it does not recognise
stops the load, because ClickHouse would otherwise fill a missing column with defaults without
saying so. Each table is replaced whole through a staging table, after its row count is checked
against the converter's. The download is pinned to the source's last commit, so the monitor can
check exact counts.

## See also

- [`kexp`](../kexp/) — every play on KEXP since 2001, with MusicBrainz ids
- [`abc_radio`](../abc_radio/) — plays on the Australian Broadcasting Corporation's music stations
- [`musicbrainz`](../musicbrainz/) — artists and recordings, which `somafm_plays` joins by name
  only; see [`queries/05_musicbrainz_artists.sql`](queries/05_musicbrainz_artists.sql)
