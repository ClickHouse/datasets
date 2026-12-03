# ABC radio — every song played on the Australian Broadcasting Corporation's music stations since 2014

The play logs of the ABC's music stations: triple j, triple j Unearthed, Double J, ABC Jazz,
ABC Country, ABC Classic, Classic 2, ABC Kids listen and the Hottest 100 station. One row is one
play, logged to the second, with the recording, its credited artists (composer, performers and
conductor for classical) and the release it was filed under. These are the plays that feed the
"recently played" lists on the ABC's sites and apps.

- Source: <https://music.abcradio.net.au/api/v1/plays/search.json> and
  <https://music.abcradio.net.au/api/v1/services.json> (the station list)
- Coverage: from the first play the API holds, 2014-04-27 06:49:01 UTC, to today
- Updates: daily; each run fetches today and the two days before it again
- License: **none stated.** The API is public and anonymous, and neither it nor the
  music.abcradio.net.au site says anything about terms of use for the data. The play logs are
  factual records (this song at this time on this station); the titles and names in them are
  ABC's metadata. It is loaded on that basis; anyone republishing it further should know that the
  ABC has granted nothing explicitly.

## Tables

| Table | Rows | Description |
|---|---|---|
| `abc_radio_plays` | ~11.3 million (estimated) | one play: time, station, recording, artists, release, countdown placing |
| `abc_radio_days` | ~4,600 (one per day) | the ledger: the API's own count of plays per UTC day, and what was loaded |
| `abc_radio_stations` | 10 | the station list, `service_id` to name |

The play count is an estimate from the API's `total` for one day per month, 2014-05 to 2026-11:
2,465 plays a day on average, from about 1,900 a day in 2014-2017 to 3,000 a day since 2024 as
stations were added (Classic 2 and Kids listen around 2016, the Hottest 100 station later).

`abc_radio_plays` is a ReplacingMergeTree on (station, played_time, play_id): recent days are
loaded again on every run, so use `FINAL` for exact counts.

## What is in a play, and what is left out

Kept: the play id, time and station; the recording id, title, duration and version note; ABC's
display artist line; every credited artist as parallel arrays of id, name, type (primary, featured,
primaryComposer, performer, conductor, arranger), role (the instrument of a performer) and ABC's
is-Australian flag; the release ABC attached to the play (id, title, format, year, label, catalogue
number) and the ids of every release the recording is on; and the countdown the recording placed
in (`countdown` = '2023', `countdown_position` = 1 is that year's Hottest 100 winner).

Left out, on purpose:

- **Artwork** - each release and artist carries its cover in eight resized variants, which is most
  of the 1.1 MB a page of 100 plays weighs. All of it is URLs into ABC's image resizer.
- **The `summary.links`** - Spotify, Apple Music and YouTube *search* URLs built from the title and
  artist. They are a function of two columns already here.
- **Artist and release links** - Unearthed profile URLs and ABC Classic composer pages, present on a
  minority of artists.
- **The artist list of each release**, which repeats the recording's artists in nearly every case.
- `recording.description`, null in every play inspected.

## Things to know before querying

- **Times are UTC.** The stations broadcast on Australian eastern time; use
  `toTimeZone(played_time, 'Australia/Sydney')` for the local hour or the local day.
- **The is-Australian flag is ABC's, and is NULL for about half of all credits.** Treat NULL as
  "not said", not as "not Australian".
- **ABC Classic is thinly logged in places**: 20 plays on 2014-06-01 and none on some days around
  2016, against 140-190 a day in recent years. The gap is in the API, not in this load.
- **The text is as logged.** Some 2014 titles carry mojibake (a typographic quote stored as `â`),
  and a classical credit sometimes has a composer whose name is empty.
- **ABC Dig Music (`dig`)** has plays only in the first days of the log (216 on 2014-04-27): it
  became Double J at the end of April 2014.

## Loading

Per UTC day: the API's `total` is capped at 10,000, and a day across all stations holds at most
about 3,100 plays, so one request window per day pages through cleanly (`from`/`to` are both
inclusive, so the window is 00:00:00 to 23:59:59). Every page of the day is saved, the distinct play
ids are checked against `total` (exact on every closed day tested), the day is inserted in one
statement and then recorded in the ledger. The populate goes newest first, two days in flight:
about 115,000 requests, 120 GB over the wire. The smoke test averaged 0.9-1.1 seconds of wall
time per page with two workers, so the whole history is roughly 30-35 hours, and the table about
1 GB (100 bytes a play compressed on 15,000 rows; larger parts will do better). It is resumable at any point.

The daily update is the same loader: a day counts as settled only once it has been fetched a full
day after it ended, so every run picks up today, the two days before it, and anything older the
ledger is missing. Three consecutive failed days stop the run (a refusing API would otherwise turn
the rest of the queue into a silently partial dataset), and the next run resumes.

    lib/run.sh abc_radio populate
    ABC_RADIO_ONLY=2019-07-01 lib/run.sh abc_radio populate      # smoke test: one day
    ABC_RADIO_FROM=2026-11-01 ABC_RADIO_TO=2026-11-07 lib/run.sh abc_radio populate

The monitor reconciles the table against the API's own count for every day in the ledger, requires
a ledger row for every day since 2014-04-27, and checks freshness.

## Example

```sql
-- triple j's most played songs of 2025
SELECT any(artist) AS artist, any(title) AS title, count() AS plays
FROM abc_radio_plays FINAL
WHERE station = 'triplej'
  AND toYear(toTimeZone(played_time, 'Australia/Sydney')) = 2025
GROUP BY recording_id
ORDER BY plays DESC
LIMIT 20
```

More in [queries/](queries/): the Unearthed-to-triple j pipeline, the Hottest 100 winners'
afterlife, how Australian each station is, song lengths over time, and the composers ABC Classic
leans on.
