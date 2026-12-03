# TVmaze — the TV database: shows, episodes, cast, crew, seasons and alternate titles

Every show in [TVmaze](https://www.tvmaze.com), about 92,000 of them from scripted drama to news,
sport, reality and web series, with every episode (specials included, and future episodes as far
as the schedule goes), the main cast and crew, the people in them, seasons, networks and
streaming services, and alternate titles. Crawled show by show from TVmaze's public API and kept
current daily.

- Source: the [TVmaze API](https://www.tvmaze.com/api): the update index
  `https://api.tvmaze.com/updates/shows`, and per show
  `/shows/<id>?embed[]=cast&embed[]=crew&embed[]=akas&embed[]=seasons` and
  `/shows/<id>/episodes?specials=1`
- Coverage: every show in TVmaze's update index - 91,605 on 2026-11-28, ids 1 to 96,116
- Updates: daily. Only the shows that changed since the last run are fetched again (303 in the
  24 hours to 2026-11-28); shows TVmaze deletes are removed
- License: **CC BY-SA 4.0**. TVmaze: "Use of the TVmaze API is licensed by CC BY-SA. This means
  the data can freely be used for any purpose, as long as TVmaze is properly credited as source
  and your usage complies with the ShareAlike provision. You can satisfy the attribution
  requirement by linking back to TVmaze from within your application or website, for example
  using the URLs available in the API." Every show, episode, season and person row carries its
  tvmaze.com `url` for that purpose. License text:
  <https://creativecommons.org/licenses/by-sa/4.0/legalcode>. Data © TVmaze, <https://www.tvmaze.com>.

## Tables

Row counts are **estimates** until the first full load: the shows are the index's own count, the
rest are extrapolated from a random sample of 200 shows and carry wide error bars, because
episode counts are very skewed (daily soaps and news programmes run to thousands each).

| Table | Rows (est.) | Description |
|---|---|---|
| `tvmaze_shows` | 91,605 | one per show: type, language, genres, status, dates, network or web channel, rating, IMDb/TheTVDB ids, poster, summary |
| `tvmaze_episodes` | ~6 million | one per episode, specials included: season, number, type, air date and UTC time, runtime, rating, summary |
| `tvmaze_cast` | ~270,000 | show-level cast credits in billing order: person, character, self/voice |
| `tvmaze_crew` | ~160,000 | show-level crew credits: creator, executive producer, composer... |
| `tvmaze_seasons` | ~210,000 | one per season, with its own network, dates and episode order |
| `tvmaze_akas` | ~80,000 | alternate titles, by country |
| `tvmaze_people` | ~200,000 | everyone credited in a cast or crew: birthday, death date, gender, country |
| `tvmaze_networks` | a few thousand | broadcast networks and web channels, with country and time zone |
| `tvmaze_show_json` | 91,605 | the raw API responses per show, the source of all of the above; query with `FINAL` |
| `tvmaze_builds` | 8 per run | the loader's ledger |

Every table's `.sql` file describes its columns.

## How it is loaded

TVmaze has no bulk download, but it has an update index: `/updates/shows` lists every show with
the time it last changed, and TVmaze marks a show changed when anything under it changes - "creating,
deleting or updating an episode or an episode's gallery item will mark the episode's show as
updated". So each run

1. fetches the index (one request);
2. compares it with `tvmaze_show_json FINAL`, which holds each show's `updated`: shows missing
   from the table or older there are fetched, two requests each
   ([`fetch.py`](fetch.py)), in batches of 500 that are inserted as they complete;
3. writes a tombstone for every loaded show that has left the index, or that answers 404, or
   whose id now redirects to another show (a merge) - `tvmaze_show_json` is a
   `ReplacingMergeTree(fetched_at, deleted)`, so `FINAL` hides them;
4. rebuilds every normalised table whole from `tvmaze_show_json FINAL`
   ([`extract/`](extract/)) through a staging table and a swap, and records the row counts in
   `tvmaze_builds`.

The first run is the whole crawl: about 184,000 requests, 27 hours at 2 requests a second (1.05 s a
show measured), which is what TVmaze's documentation promises not to refuse ("at least 20 calls
every 10 seconds per IP address"). It is resumable at any point: the table is its own ledger,
and an interrupted batch inserted twice collapses to one row per show under `FINAL`. A 429 is
retried after a growing pause as TVmaze asks; twenty shows failing in a row stops the run rather
than spending the queue, and a run that ends with more than 1,000 shows still unloaded fails.

Because the normalised tables are rebuilt from scratch each day, an episode or credit TVmaze
deletes is gone from them the next day.

## Decisions

- **Specials are included.** The episode embed leaves specials out, and they matter for some
  shows (101 of Doctor Who's 254 episodes), so the episode list is fetched separately with
  `specials=1`. Across a random sample they are 0.6% of episodes. `type` is `regular`,
  `significant_special` or `insignificant_special`; specials have a null `number`.
- **Summaries are HTML, as published** (`<p>`, `<b>`, `<i>`). Stripping is lossy and easy at
  query time:
  `replaceRegexpAll(replaceRegexpAll(summary, '<[^>]+>', ''), '&amp;', '&')`. Many episodes have
  no summary at all.
- **Images are URLs** to TVmaze's CDN (`static.tvmaze.com`), not copies.
- **Dates are `Date32`** and air times `DateTime64`: TVmaze has shows premiering in the 1930s.
  `schedule_time` and `airtime` are local to the network's country (`tvmaze_networks.timezone`);
  `airstamp` is the same moment in UTC.
- **Ids are TVmaze's**, and `https://www.tvmaze.com/<shows|episodes|people|seasons|characters>/<id>`
  is always a valid link.

## What is left out

- **Guest cast and guest crew.** The API has them per episode only (`/episodes/<id>/guestcast`):
  one request for each of ~6 million episodes, over a month of crawling at the documented rate,
  repeated whenever an episode changes. `tvmaze_cast` and `tvmaze_crew` are the show-level
  credits, the regulars TVmaze lists on a show's page.
- **People with no show-level credit.** `tvmaze_people` is built from the people embedded in
  cast and crew credits, so it lacks people who only have guest roles; `/people?page=N` would
  add them, but as names with no credits to join to.
- **Alternate episode lists** (DVD order and the like), **image galleries** and **character
  pages** - one request per show or per character each, for little that is queryable.
- **`/schedule/full`**, the next weeks of the schedule: every episode in it is already in
  `tvmaze_episodes`.

## Example

```sql
-- The longest-running shows still on air.
SELECT name, country_code, premiered, episode_count, url
FROM tvmaze_shows
WHERE status = 'Running' AND type = 'Scripted'
ORDER BY premiered
LIMIT 20;
```

More in [`queries/`](queries/): what is loaded by country, the rise of streaming, networks by
rating, the busiest actors, whether season finales rate higher, and what airs in the next 24 hours.
