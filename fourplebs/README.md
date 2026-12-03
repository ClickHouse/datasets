# 4plebs — a billion 4chan posts from eleven boards, including the deleted ones

4chan keeps nothing. A thread is bumped to the top of the board by each reply, falls off the
last page when the replies stop, and is gone within hours. Everything in this dataset exists
because a scraper was watching at the time, which is what makes an imageboard archive a primary
source rather than a copy of one.

[4plebs](https://archive.4plebs.org/) is the longest-running public 4chan archive. It runs
**FoolFuuka** with the **Asagi** scraper — the standard stack for this — and publishes its whole
text database to the Internet Archive roughly once a year.

- Source: [archive.org/details/4plebs-org-data-dump-2026-01](https://archive.org/details/4plebs-org-data-dump-2026-01)
  — 96.1 GB in eleven `.csv.tar.gz`, one per board, uploaded by 4plebs' operator
- Coverage: **2010 to the dump date**, eleven boards, 1,016,204,966 posts. /pol/ is half of
  it; /tv/, /sp/ and /tg/ are most of the rest
- Updates: twice-yearly check; a new dump replaces everything, because each is the whole
  archive again rather than an increment
- License: **none** — see [On copyright](#on-copyright)

## Tables

| Table | Rows | What it is |
|---|---|---|
| `fourplebs_posts` | 1.02 B | **every archived post**, with its thread, its attachment metadata and whether it was deleted |
| `fourplebs_boards` | 11 | one row a board, with its span and counts |
| `fourplebs_files` | 11 | the loader's ledger: which dump each board came from |

There is no separate threads table: `WHERE op` gives one row per thread, with the title, the
sticky and locked flags and the thread number that every reply carries.

## What it has that 4chan does not

**The deleted posts.** A post removed by a moderator stays in the archive with `deleted` set —
**12.4 million of them**, 0.96% of /pol/ and 2.2% of /sp/. They are *longer* than the posts that
survived on nine of the eleven boards, which is not what you would guess. This is one of the few places the *removed*
content of a large platform can be studied at all, and it is the reason researchers use 4plebs
rather than scraping the live site.

**Thirteen years.** The live board holds a few hours. `fourplebs_boards` gives the real span of
each one; /pol/ starts in September 2013.

**Ghost posts.** `subnum` is non-zero on posts that exist only in the archive — made through
FoolFuuka itself, after the thread died on 4chan. They reuse their parent's post number with an
incrementing `subnum`, so **`(board, num, subnum)` is the key and `num` alone is not**: joining
to another 4chan dataset on `num` will match ghosts against the originals.

## What it does not have

**IP addresses and delete passwords.** Asagi's board schema has 32 columns and the published
dump has 27. The five it holds back are `doc_id`, `media_id`, **`poster_ip`**, **`delpass`** and
`exif` — and the two in bold are the reason this is publishable at all. Nothing here can be
traced to a person by this dataset.

**Nothing. The images are here too** - see below. What `fourplebs_posts` carries is the
metadata: `media_filename` as the poster had it, `media_orig` as 4chan renamed it, `media_hash`
(base-64 MD5, so the same image reposted is the same hash), the dimensions and the size.

**Toxicity scores and named entities.** Those are in [`fourchan_pol`](../fourchan_pol/), which
covers /pol/ from June 2016 to November 2019 with a Perspective API score and a spaCy entity
list on every post. The two datasets overlap on /pol/ for that window and join on
`fourplebs_posts.num = fourchan_pol_posts.no`, which is the practical way to get both the
enrichment and the long span.

## What the text is

This is uncurated 4chan. `/pol/` — the Politically Incorrect board, half the rows —
contains racism, antisemitism, misogyny and calls for violence, in volume rather than as an
aberration. There are no toxicity scores here to filter on; `fourchan_pol` has them for the
2016–2019 window, and `comment LIKE` is the blunt instrument for everything else.

Posts can also contain personal information about identifiable people, posted by third parties.
It is republished unmodified, as 4plebs publishes it and as the research literature uses it, and
nothing has been added to make anyone easier to find.

## The images

`fourplebs_images` is the files themselves - about 32 terabytes across the eleven boards,
published by 4plebs' operator as per-board tarballs on the Internet Archive and stored here as
rows. 4chan deletes images within hours; this is the picture half of the archive, and nothing
else holds it in a form you can query.

```sql
SELECT i.image FROM fourplebs_images AS i
INNER JOIN fourplebs_posts AS p ON p.board = i.board AND p.media_orig = i.media_orig
WHERE p.board = 'pol' AND p.num = 456789012
```

`media_orig` - 4chan's own name for the file, a millisecond timestamp and a counter - is the
join key, and the tarballs are named by it, so there is no mapping table. `media_filename` on
the post is what the *poster* called it, which is neither unique nor usually true.

The blob is stored with `CODEC(NONE)`. JPEG, PNG and WebM are already compressed; running LZ4
over them costs processor time on every read and write and returns a fraction of a percent. The
column is the file byte for byte as 4chan served it.

The archive carries full-size images only - no thumbnails - and the dated snapshots are each
the whole archive again rather than increments, so there is no update cron: a newer complete
dump is another thirty-two terabytes and a decision rather than a job. The load is resumable at
the tarball, which it has to be, because at a rate archive.org is happy to serve one client -
measured at 11 MB/s with sixteen connections to a single file - thirty-two terabytes is about
thirty-four days.

Everything in [What the text is](#what-the-text-is) applies to the pictures, more so. Nothing
has been filtered, scored or classified.

## On copyright

These are posts written by anonymous individuals and **no license was ever granted for them**.
4chan's terms claim a license for 4chan; the posters granted nothing to anybody else; 4plebs
asserts nothing over the archive and attaches no license to the dump.

It is treated here the way [`usenet`](../usenet/) is treated, and for the same reasons: the
archive has been public for more than a decade, it is published deliberately by its operator on
the Internet Archive, it is the established record that the research literature is built on, and
it is not offered under any license this collection can grant.

4plebs' own site returns 403 to us, so nothing here was scraped from it. The only requests this
dataset makes are to archive.org, for files that 4plebs put there to be downloaded.

## The timestamps are not timestamps either

Asagi stores the **America/New_York wall clock as if it were a Unix timestamp**, and it follows
daylight saving. Read the dump as UTC and every post in it is four or five hours into the
future. Two proofs, both reproducible from this collection:

- 187 /pol/ posts of 1 January 2017, matched by post number against
  [`fourchan_pol`](../fourchan_pol/) — which carries 4chan's own API timestamp — are out by
  exactly 18,000 seconds on every one.
- the hour 02:00–02:59 is **entirely absent** from the stored values on every US spring-forward
  date (2015-03-08, 2016-03-13, 2017-03-12, 2018-03-11, 2019-03-10, 2021-03-14) while 00, 01,
  03, 04 and 05 are all present. That is the DST gap, and a fixed offset would not produce it.

`time` here is the reinterpreted value and agrees with 4chan's API to the second.

## The CSV is not CSV, and that is the whole engineering problem

The dump is MySQL `SELECT ... INTO OUTFILE`: fields terminated by `,`, enclosed by `"`, escaped
by `\`, and NULL written as a bare `\N`. No CSV reader will take it. ClickHouse's wants `""` for
an embedded quote and treats a backslash as ordinary data, so a comment containing a quote —
which MySQL wrote as `\"` — ends the field early and **shifts every column after it, silently**.
A loader that does not handle this produces a table that looks fine and is wrong.

`asagi2tsv.c` bridges it in forty lines, on the observation that MySQL's escaping *is*
ClickHouse's TabSeparated escaping: `\n`, `\r`, `\\` and `\N` mean the same thing on both sides,
and `\"` reads back as `"` because TSV returns the character itself for an escape it does not
recognise. So the only work is dropping the enclosing quotes — unescaped, they can only be
enclosures — and turning the unquoted commas into tabs. It runs at 680 MB/s, which matters when
the input is 360 GB.

Each board is then one pipe with nothing written to disk:

```
curl | zcat | tar -xO | asagi2tsv | clickhouse-local | writer
```

## See also

- [`fourchan_pol`](../fourchan_pol/) — the same board, 2016–2019, with toxicity scores and
  named entities; joins on the post number
- [`usenet`](../usenet/), [`textusenet`](../textusenet/) — the same kind of corpus from thirty
  years earlier, with names attached
- [`hackernews`](../hackernews/), [`stackoverflow`](../stackoverflow/) — moderated forums, for
  contrast
