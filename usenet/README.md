# Usenet — 1982–1991 and 2003–2021

Two archives of the same network, thirty years apart, from the two people who happened to keep
one. Neither was ever meant to be a corpus.

**The tapes.** 2,084,976 articles from the 141 magnetic tapes Henry Spencer kept at the
University of Toronto's Department of Zoology, which quietly archived the whole of Usenet while
it was still small enough for one site to hold. Nobody else did. When the tapes were read in the
2000s they turned out to be the only surviving record of the net's first ten years, and they are
where Google Groups' early history came from.

**The spool.** About a billion more articles from a working news server, dumped to the Internet
Archive in 2022 as 1,914 gzipped tarballs — one per top-level hierarchy, 0.98 TB in all. Where
the tapes are the beginning, this is Usenet in middle age: a text network still carrying real
traffic, in German and Italian and Japanese as much as English, filling up with spam.

The two do not overlap. Between them they cover 1982–1991 and 2003–2021, and neither has the
eleven years in the middle.

- Sources: [utzoo-squashed-fs](https://archive.org/details/utzoo-squashed-fs) (1.65 GB squashfs,
  11 GB unpacked) and
  [`textusenet-backup_*`](https://archive.org/search?query=identifier%3Atextusenet-backup_%2A)
  (30 items, 1,914 tarballs, 0.98 TB)
- Updates: none. The tapes ended in 1991 and the spool in 2021 — see [`update/`](update/)
- License: **none, and that is the honest answer** — see *On copyright*

## Tables

| Table | Rows | Description |
|---|---|---|
| `usenet_articles` | 2,084,976 | one article off the tapes: headers, body, UUCP path, threading |
| `usenet_tapes` | 218 | the load ledger, one row per tape |
| `usenet_text_articles` | ~1 billion | one article off the spool, 2003–2021 |
| `usenet_text_tarballs` | 1,914 | the load ledger, one row per tarball |

## What this archive has that nothing else does

**The UUCP bang paths.** `route` is the `Path:` header — the actual store-and-forward hop list a
message took across the pre-internet network, read right to left:

```
utzoo!utgpu!jarvis.csri.toronto.edu!rutgers!mailrus!ames!ncar!tank!shamash!nis!sialis!orbit!pnet51!philo
```

[`queries/03`](queries/03_the_uucp_network.sql) reconstructs the 1980s backbone from it: utzoo,
utgpu, uunet, watmath, clyde, cs.utexas.edu — the machines the net actually ran through.

**The Great Renaming**, visible as a table. In 1986–87 Usenet replaced the flat `net.*`
hierarchy with the Big Seven. [`queries/05`](queries/05_the_great_renaming.sql):

| year | net.* | comp.* |
|---|---|---|
| 1985 | 232,156 | 0 |
| 1986 | 91,527 | 8,268 |
| 1987 | 990 | 112,746 |
| 1988 | 0 | 185,735 |

## It stops two months before Linux

The tapes end in June 1991; July has 225 stragglers and then nothing. Linus Torvalds posted
*"What would you like to see most in minix?"* to `comp.os.minix` on 25 August 1991. The archive
has 16,240 `comp.os.minix` articles and misses that one by eight weeks.

## The newsgroup comes from the header, not the path

The archive's directory layout is **not consistent**: `b127/comp/ai/4268.txt` puts the group
straight under the tape, while `news079f1/b99/news/sysadmin/783.txt` interposes a volume
directory, and the `Scavenged` tree is deeper again. An earlier version of this loader read the
path as a group name and invented **25,129 newsgroups** — `b1.advising` for a group called
`advising` — where Usenet had about 4,100. The `Newsgroups` header is present on 99.5% of
articles and is authoritative; the path is kept only as provenance.

**A fifth of articles are crossposted**, and the archive stores each one once. So `newsgroup` is
only the *first* group the author listed, and the honest filter for "articles in this group" is:

```sql
WHERE has(newsgroups, 'comp.lang.c')     -- not  newsgroup = 'comp.lang.c'
```

## 1980s headers are not clean

51,009 articles (2.4%) have no parseable `Date` and are loaded with a zero date rather than
dropped — exclude them with `date > '1979-01-01'`. 10,919 have no `Newsgroups` header at all.
Six group names are malformed in the source and kept as they are, including
`triangle.grpah␈␈␈aphics`, where the poster typo'd and corrected it with backspace characters
on a 1980s terminal.

## The spool: what is and is not in it

The tarballs are whatever hierarchies that server carried, and the famous ones are only half
there. `rec` (408 GB on its own, 42% of the archive), `misc`, `talk`, `soc` and `sci` are here.
**`comp`, `news`, `alt` and `humanities` are not** — those items were never uploaded, and the
letters `a`, `c`, `e`, `g`, `h`, `n` and `u` are simply missing from the thirty. So there is no
`comp.lang.c` in this table, and the only `comp.*` articles in this dataset are the 1980s ones
off the tapes.

Most of the rest is national and provider hierarchies, which is the interesting part: `de`
(63 GB), `it` and `italia` (62 GB together), `japan`, `dk`, and ISP-local trees like `telepac`
(Portugal Telecom), `lada`, `viwa`, `quicknet` and `24hoursupport`.

### Which group column to filter on

An article appears **once**, filed under one group's directory, even when it was crossposted to
several — the same as the tapes. But 14% of articles name a *different* group first in their own
`Newsgroups` header than the directory they were filed under, so the two columns answer
different questions:

```sql
WHERE spool_group = 'rec.arts.movies'      -- the copy this server filed there. The sort key,
                                           -- so it prunes, and it counts each article once.
WHERE has(newsgroups, 'rec.arts.movies')   -- every article posted to the group, including the
                                           -- ones filed under some other group it went to.
```

`newsgroup` is the first name in the header, kept for symmetry with `usenet_articles`.

### Headers are decoded, bodies are not

Subjects and author names arrive RFC 2047 encoded — `=?iso-8859-1?Q?Gr=FC=DFe?=` — which in the
German, Italian and Japanese hierarchies is most of them. `subject`, `from`, `organization` and
`sender` are decoded to UTF-8 on load, because that encoding is self-describing and exists to be
undone. **`body` is left exactly as it arrived**: its encoding is only ever *described*, by
`content_type`, and a wrong guess is unrecoverable. 4% of bodies are not valid UTF-8. The one
change made to them is that the `\r\n` of the wire protocol becomes `\n`, so that a multi-line
pattern can match.

### Loading it

```
usenet/populate/run.sh      # days, and restartable; re-running skips what is already loaded
```

0.98 TB will not download in one sitting without something going wrong, so each tarball is its
own unit: fetched, parsed, moved into the table, written to `usenet_text_tarballs`, deleted. The
ledger is what makes a re-run cheap — it is read first and nothing in it is fetched again. Small
tarballs are batched, because the staging-and-swap costs about ten seconds of object-storage
round trips whatever is in it and 1,705 of the 1,914 are under 10 MB.

Two things about the Internet Archive are worth knowing before changing any of this.
`archive.org/download/<item>/<file>` is a 302, and from this host it redirects to European nodes
that often will not accept a connection at all; every item's metadata names its own two storage
nodes, and those answer in under a second, so the URL is built from the metadata rather than
followed. And a single connection to a node gives about 3 MB/s where eight give 100 MB/s, which
for `rec.tar.gz` is the difference between an hour and a fortnight — hence `aria2c`, for the
tarballs big enough to be worth the extra request.

## On copyright

These are posts written by individuals between 1982 and 2021, and **no licence was ever granted
for them** — Usenet predates the idea, and the spool is a server operator's backup of other
people's words. The archive has nonetheless been public for about
twenty-five years: the University of Toronto released the tapes, Google hosted them from 2001,
and the Internet Archive hosts them now. It is treated here as the established public historical
record that it is, and it is not offered under any licence this collection can grant.

The Internet Archive upload is titled *"NOT the UtZoo usenet archive"* and its description reads
*"This is absolutely \*NOT\* the utzoo usenet archive... I certainly didn't unpack them all and
create a squishfs filesystem"*. It is, and they did; the wink is about exactly this.

## What else is out there

Searched and rejected, for the record:

| Source | Why not |
|---|---|
| Internet Archive `usenet-*` (giganews) | Terabytes, but overwhelmingly **binaries** — `alt.sex` alone is 1.77 TB. |
| `OwnedByDanes/Usenet-Corpus-1980-2013` (HF) | 7.4 GB covering 1980–2013, but **gated**: manual approval required. |
| `mrinaldi/UsenetArchiveIT` (HF) | 50 GB, keeps author and timestamp — but Italian-only and no licence stated. |
| `mii-community/UsenetArchiveIT-conversations` (HF) | Apache-2.0 and 18 GB, but reshaped into LLM chat turns: **authors, dates and threading are gone**. A training corpus, not an archive. |

## Loading the tapes

```
usenet/populate/run.sh      # ~20 minutes for the tapes, then the spool; both are idempotent
USENET_TEXT_SKIP=1 usenet/populate/run.sh    # the tapes alone
```

The squashfs has no streaming reader, so it is unpacked to disk, walked, and removed again.

## See also

- [`enron`](../enron/) — the other large email/news corpus here, and the other one where the
  obvious unique key turns out not to be one
- [`hackernews`](../hackernews/), [`stackoverflow`](../stackoverflow/) — what replaced it
