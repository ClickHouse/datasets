# AO3 — every fan work on Archive of Our Own, as of February 2021

The one-time data release that [Archive of Our Own](https://archiveofourown.org) made in March
2021 "for fan statisticians": all 7,269,693 works on the site on 2021-02-26, with creation
date, language, word count, completion and the tags on each, and all 14,467,138 tags, with
their type, synonym structure and use counts. 52.4 billion words of fan fiction, described
but not included.

- Source: [Selective data dump for fan statisticians](https://archiveofourown.org/admin_posts/18804)
  (AO3 News, 2021-03-21) — one zip of two CSVs, 417 MB
- Coverage: every work and tag on AO3 from 2008-09-13 to 2021-02-26
- Updates: none. AO3 said it hoped to release data regularly one day and has not; this is
  the only release
- License: **none stated**. AO3 published it as "a one-time release of data for all of our
  users" and invited people to share what they make with it

## Tables

| Table | Rows | Description |
|---|---|---|
| `ao3_works` | 7,269,693 | one work: created, language, words, complete, restricted, tag ids |
| `ao3_tags` | 14,467,138 | one tag: type, name, canonical or not, uses, the canonical tag it merges into |

## What the release does not have

No work ids, titles, authors, summaries, text, kudos, hits or comments. Works cannot be linked
back to AO3. `work_number` is just the row's position in the released file, added so that rows
can be told apart. AO3's mapping of fandoms to media categories ("Anime & Manga", "TV Shows") is
not included either, so the release cannot say which fandoms are anime; see
[`queries/04_east_asian_fandoms.sql`](queries/04_east_asian_fandoms.sql) for the closest proxy.

## Tag names under five uses are redacted

AO3 withheld the name of every tag used fewer than five times:
12,845,163 tags, 89% of them, are named `Redacted`. Their id, type and merger survive, so
a redacted synonym still folds into its canonical tag, and that is how to count: a work's tag
may be a synonym (`canonical = false` with a `merger_id`), and AO3's own pages count the
canonical tag.

```sql
SELECT if(merger_id IS NULL, id, assumeNotNull(merger_id)) AS canonical_id FROM ao3_tags
```

## One tags column for everything

`tags` on a work holds every kind of tag together: its rating (tags 9–13), archive warnings,
category (F/M, M/M…), fandoms, relationships, characters and freeform tags. Join `ao3_tags` and
filter on `type` to pick one kind.

## Small inconsistencies in the release

The release is very nearly self-consistent, and the monitor holds it to these exact numbers:

- 8,213 of the 119,146,249 tag references on works name a tag that is not in the tags file.
- 20 of the 3,466,917 `merger_id`s point at a tag that is not in the file.
- 209 works do not carry exactly one rating: 158 have none, 51 have two.
- 2,268 works have no word count, and 3 have no tags at all.

## How it is loaded

The works CSV has a header with a trailing comma (seven names for six columns) and no ids, so
it is read positionally, numbered by line, and every boolean is checked to be `true` or `false`
rather than coerced. Both tables are loaded through staging and checked against the release's
exact row counts.

## See also

- [`mangabaka`](../mangabaka/), [`anime_offline_database`](../anime_offline_database/) and
  [`vndb`](../vndb/) — the manga, anime and visual novels that a large share of these works
  are about
