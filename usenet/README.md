# Usenet — the first decade, 1982–1991

2,084,976 articles from the 141 magnetic tapes Henry Spencer kept at the University of Toronto's
Department of Zoology, which quietly archived the whole of Usenet while it was still small
enough for one site to hold. Nobody else did. When the tapes were read in the 2000s they turned
out to be the only surviving record of the net's first ten years, and they are where Google
Groups' early history came from.

- Source: [archive.org/details/utzoo-squashed-fs](https://archive.org/details/utzoo-squashed-fs) —
  a 1.65 GB squashfs, 11 GB unpacked
- Coverage: **February 1982 to June 1991**, 2,650 primary newsgroups, 4,100 groups in total
- Updates: none. The tapes ended in 1991 — see [`update/`](update/)
- License: **none, and that is the honest answer** — see *On copyright*

## Tables

| Table | Rows | Description |
|---|---|---|
| `usenet_articles` | 2,084,976 | one article: headers, body, UUCP path, threading |
| `usenet_tapes` | 218 | the load ledger, one row per tape |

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

## On copyright

These are posts written by individuals between 1982 and 1991, and **no license was ever granted
for them** — Usenet predates the idea. The archive has nonetheless been public for about
twenty-five years: the University of Toronto released the tapes, Google hosted them from 2001,
and the Internet Archive hosts them now. It is treated here as the established public historical
record that it is, and it is not offered under any license this collection can grant.

The Internet Archive upload is titled *"NOT the UtZoo usenet archive"* and its description reads
*"This is absolutely \*NOT\* the utzoo usenet archive... I certainly didn't unpack them all and
create a squishfs filesystem"*. It is, and they did; the wink is about exactly this.

## What else is out there

The 2003-2021 half of this story is a dataset of its own: [`textusenet`](../textusenet/), the
0.98 TB spool backup of 1,914 text hierarchies. The tapes stop in June 1991 and that one starts
in 2003, so between them they cover both ends of Usenet's life and neither has the middle.

Searched and rejected, for the record:

| Source | Why not |
|---|---|
| Internet Archive `usenet-*` (giganews) | Terabytes, but overwhelmingly **binaries** — `alt.sex` alone is 1.77 TB. |
| `OwnedByDanes/Usenet-Corpus-1980-2013` (HF) | 7.4 GB covering 1980–2013, but **gated**: manual approval required. |
| `mrinaldi/UsenetArchiveIT` (HF) | 50 GB, keeps author and timestamp — but Italian-only and no license stated. |
| `mii-community/UsenetArchiveIT-conversations` (HF) | Apache-2.0 and 18 GB, but reshaped into LLM chat turns: **authors, dates and threading are gone**. A training corpus, not an archive. |

## Loading

```
usenet/populate/run.sh      # ~20 minutes; needs ~15 GB free for the unpack
```

The squashfs has no streaming reader, so it is unpacked to disk, walked, and removed again.

## See also

- [`textusenet`](../textusenet/) — the same network twelve years later, off a news server's
  spool rather than off tape
- [`enron`](../enron/) — the other large email/news corpus here, and the other one where the
  obvious unique key turns out not to be one
- [`hackernews`](../hackernews/), [`stackoverflow`](../stackoverflow/) — what replaced it
