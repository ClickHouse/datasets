# Podcast Index — every podcast feed there is

4,768,189 RSS feeds: title, description, categories, language, artwork, hosting provider,
episode count, and the dates of the oldest and newest episode in each one. It is a census of
podcasting taken from the outside — not a chart, not a top-500, but everything, including the
part nobody looks at.

The part nobody looks at is most of it. **15% of these feeds have published anything in the last
year.** The single largest group of the ones that stopped is the 916,439 that published exactly
once. And four feeds in every ten are hosted by one company — Spotify's Anchor — which is what
happens when starting a podcast becomes free.

**This is a feed index, not an episode index.** One row per feed. The episodes themselves are
not in the published database; what survives of them is the count, the two boundary dates, and
the URL and duration of the most recent enclosure.

## Where it comes from

[Podcast Index](https://podcastindex.org/) is an open index of podcast feeds, run by Podcast
Index LLC. It publishes the whole thing as a SQLite file,
[`podcastindex_feeds.db.tgz`](https://public.podcastindex.org/podcastindex_feeds.db.tgz) — 1.8 GB
of gzip that expands to about 5 GB — and rebuilds it daily. No API key is needed for that
endpoint. We download it, read it with ClickHouse's `sqlite()` table function, and replace this
table with it.

Their API documentation describes the file as "Compressed database of all non-dead feeds in the
Podcast Index database. Updated daily. Some attributes excluded. No episodes included." That is
exactly what we find: `dead` is 0 in every row, and there is one table.

### On reuse

The underlying material is podcast RSS feeds, which are published openly by their authors for
exactly this kind of retrieval; the index is an aggregation of them. We treat republishing that
aggregation as fair use, which is the basis on which this table is here.

Worth knowing, because it is not a licence grant: Podcast Index's
[Terms of Service](https://github.com/Podcastindex-org/legal/blob/main/TermsOfService.md) govern
"the APIs" and say that, unless permitted by the content owner or by applicable law, you will not
"[s]crape, build databases, or otherwise create permanent copies" of content returned from them,
nor "distribute, publicly display, or sublicense to any third-party". Those terms are written for
the API; the bulk file is published separately and deliberately, with no key and no registration.
Podcast Index's own public position has consistently been that the data is there to be used.

If you are building something commercial on this, read those terms yourself rather than taking
our reading of them.

## Tables

| Table | Rows | Description |
|---|---|---|
| `podcasts` | 4,768,189 | one row per feed |
| `podcastindex_snapshots` | one per load | which snapshot each reload came from |

(Row count as of the 2026-11-21 snapshot; it moves every day.)

## Columns worth explaining

Names are the source's with camelCase turned into snake_case: `itunesId` is `itunes_id`,
`newestItemPubdate` is `newest_item_pubdate`. Two things are shaped differently:

- **`categories`** is an `Array(LowCardinality(String))` built from the source's ten columns
  `category1` … `category10`, with the empty slots dropped. So `length(categories)` is the number
  of categories a feed actually claims, and `arrayJoin(categories)` is how you count them. Ten
  slots exist; five is the most anything uses.
- **The timestamps** are seconds since the epoch in the source and `DateTime` here, clamped at
  zero. A few `last_update` values are slightly negative — the smallest is -7200 — and would
  otherwise wrap round to 2106. Zero in `newest_item_pubdate` or `oldest_item_pubdate` means the
  index has no date, which is why they are not nullable: the source does not distinguish either.

And a few columns whose meaning is not obvious:

| Column | What it is |
|---|---|
| `created_on` | when **the index** first saw this feed, not when the podcast started. It begins in August 2020, because that is when the index did. For a podcast's birthday use `oldest_item_pubdate`. |
| `priority` | how often the index re-checks the feed: -1 never, 5 the most often. |
| `last_http_status` | the HTTP status of the most recent fetch. 0 means it has not been fetched successfully. |
| `chash` | the md5 of `title`, `link`, `language`, `generator`, `itunes_author` and `itunes_owner_name`, which the index uses for duplicate detection. Empty for about 8,700 feeds. |
| `duplicate_of` | the feed id this one duplicates, or 0. Only a few thousand rows carry it; the bulk file excludes dead feeds and most duplicates are marked dead. |
| `dead` | 0 in every row — the published file is the non-dead feeds. Kept so that a future snapshot which includes them needs no schema change. |
| `popularity_score`, `update_frequency` | internal to Podcast Index, 0–29 and 0–9 respectively, and **not documented in their API spec**. Treat them as opaque ranks rather than as counts of anything. |
| `id`, `podcast_id` | identical in every row we have checked. Both are kept because the API exposes both. |

`itunes_id` is 0 for about 1.76 million feeds — those are podcasts that are not in Apple's
directory, which is most of what makes this index more complete than Apple's.

## Dates in the feeds are what the feeds say

`oldest_item_pubdate` and `newest_item_pubdate` come from the RSS, and a feed can say anything.
Several thousand claim a first episode **before podcasting existed** — the distribution runs back
through the 1990s to 906 feeds dated 1970, which is the epoch showing through a broken `pubDate`.
The index does not correct them and neither do we.

So put a floor under any query that groups by those dates. `2004-01-01` is the right one:
podcasting started in 2004, and `queries/02` and `queries/05` both use it. Without it the oldest
podcast in the world is a feed that defaulted to midnight on New Year's Day 2000.

## How it is kept up to date

The published file has no version in its name, so its identity is its HTTP ETag. The daily update
sends one `HEAD`, compares the ETag against `podcastindex_snapshots`, and stops there if nothing
has changed; otherwise it downloads, loads into a staging table and swaps.

**Every load replaces the table.** There is no incremental form and there should not be: the
snapshot is a dump of a live database, feeds leave it when duplicates are merged or an owner asks
to be removed, and appending would leave rows behind that the index itself no longer has.

## Example queries

| | |
|---|---|
| `01_who_hosts_the_podcasts.sql` | the hosting industry, counted from outside it |
| `02_the_podcast_boom_and_bust.sql` | feeds by the year of their first episode, and how many are still going |
| `03_podfade.sql` | how many episodes a podcast gets before it stops |
| `04_what_the_world_podcasts_about.sql` | categories, and the languages behind each |
| `05_the_long_runners.sql` | twenty-two years in and still publishing |
| `06_what_generates_the_feeds.sql` | the software that writes the RSS |

The table is sorted by `(host, id)`, so anything grouped by hosting provider reads the primary
key and nothing else. That sort also buys 11% on disk over sorting by `id`, because feeds from
one provider share long URL prefixes.
