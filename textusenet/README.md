# textusenet — a news spool of the text hierarchies

A Usenet spool dumped to the Internet Archive in 2022: 1,914 hierarchies, 0.98 TB compressed,
roughly 860 million articles, one file per article in an INN/diablo directory tree. This is the
continuation of [`usenet`](../usenet/), which is the UTZOO tapes and stops in June 1991 — this
picks up long after those end, and runs to within a year of the backup being taken.

- Source: [textusenet-backup_r](https://archive.org/details/textusenet-backup_r) and 29 sibling
  items on the Internet Archive
- Coverage: **1,914 hierarchies**. Each spans the years its server carried it and no two agree:
  `dk` is 2003-02 to 2021-02, with nothing before 2003
- Updates: none. The backup is a 2022 snapshot and does not grow — see [`update/`](update/)
- License: **none**, same position as [`usenet`](../usenet/) — see *On copyright and content*

## Tables

| Table | Rows | Description |
|---|---|---|
| `textusenet_articles` | loading | one article: headers, body, UUCP path, threading |
| `textusenet_groups` | loading | the load ledger, one row per (hierarchy, newsgroup) |

## alt, comp, news and uk are not here

The archive is 30 items named for the **first letter of the hierarchy**, and the items for
`a`, `c`, `e`, `g`, `h`, `n` and `u` were never uploaded. So the two largest text hierarchies in
Usenet's history are both missing, along with `news.*` and the British groups.

What *is* here: `rec` (408 GB on its own), `misc`, `talk`, `soc` and `sci` from the Big Eight,
plus about 1,900 national, regional and ISP hierarchies — `de`, `it`, `italia`, `japan`, `dk`,
`su`, `telepac`, `lada`. That makes it unusually good for **non-English Usenet** and unusable as
a picture of Usenet as a whole. The monitor asserts the absent hierarchies stay absent, so if
the archive ever gains them the documented coverage fails loudly rather than going stale.

## The relay chains were stripped before the backup was made

The `Path` header is what makes [`usenet`](../usenet/) more than a pile of messages: a bang path
names every machine that carried an article, so the UTZOO tapes reconstruct the shape of the
pre-internet network. **That is gone here.** The server that wrote this spool rewrote `Path` to
the single token `not-for-mail` on 7,002,664 of dk's 7,002,709 articles. A few dozen kept a full
chain; the rest carry nothing.

The usable substitute is the domain in the `Message-ID`, which names the server the author
posted through. It tells the story the Path would have: Danish ISP news servers carry all of
dk.* in 2004, shut down one at a time, and Google Groups rises from 0% to 24% of all traffic by
2020 — not by growing, but by outlasting everything else.

## Some "text" hierarchies are binaries

`mp3.tar.gz` is 310 MB and contains **658 articles** — an average of 460 KB each, because they
are uuencoded binaries posted to a text group. `dk.tar.gz` is 8 GB and contains **7,002,709**
articles averaging 2.5 KB. Both are in the same collection. Article counts per byte vary by
three orders of magnitude, so sizing anything from the compressed total will be wrong.

## Streaming was tried and abandoned

Reading each tarball straight off archive.org through `tarfile` avoids ever storing 0.98 TB.
It also fails constantly: repeated `UNEXPECTED_EOF_WHILE_READING` from both urllib and curl
pulling the same file. The danger is not the failure, it is that **a truncated gzip stream ends
`tarfile` cleanly rather than raising** — a half-read hierarchy looks finished, and every group
in it would be recorded complete.

So each tarball is now fetched with `wget --continue` (resumable across the drops), checked
against the byte count archive.org states in its item metadata, and only then parsed. A short
download is caught before a row is inserted.

## A group is not contiguous in the stream

`dk/edb/.art1` and `dk/edb/spil/.art1` interleave, so a parent group is visited, left and
returned to. The first converter opened each group's output with `"w"` on every visit and
announced it on the way out — which truncated earlier work *and* raced the loader consuming it.
`dk.edb` reported 8 articles and delivered 5,041. Files are now opened once in append mode,
held in a small LRU of handles, and every group is announced exactly once at the end with its
true total. The loader refuses any group whose inserted count differs from the parsed count.

## Loading

```
textusenet/populate/run.sh                        # days; resumable
TEXTUSENET_ONLY=de,italia textusenet/populate/run.sh
TEXTUSENET_MAX_GB=50 textusenet/populate/run.sh   # skip the giants
TEXTUSENET_BATCH_MB=4096 textusenet/populate/run.sh
```

Hierarchies are attempted **smallest first**, so a run produces usable data within minutes
rather than after the 408 GB `rec` tarball.

### Peak disk is the tarball plus two batches, whatever the hierarchy

The first loader parsed a whole hierarchy to per-newsgroup TSVs before inserting anything, so
the entire thing existed twice over: `dk`'s 8 GB tarball produced 17 GB of TSV, and `rec` at
408 GB would have wanted around 870 GB on top of the tarball — more than this machine has free.

The converter now cuts the parse into fixed-size batches and hands each one over as it fills,
alternating between two files so the next batch is parsed while the last is being inserted.
Loading `bit` with 64 MB batches holds 810,113 articles' worth of parsing in two files of 67 MB
and 44 MB. `rec` needs about 412 GB rather than 1.3 TB, and the number does not grow with the
hierarchy.

### A hierarchy is all or nothing

Rows go to a per-hierarchy staging table and move into `textusenet_articles` in a single step at
the end, with the ledger written in the same step — so the table never holds a hierarchy the
ledger does not describe. The older loader recorded each newsgroup as it went, which sounds
safer and is not: interrupt it between an insert and its ledger row and the restart loads those
articles again. That is a real bug this collection has already produced, with four articles of
`dumm-net.boxwerbung` arriving twice.

Interrupting is still cheap. A checkpoint records the tar member the last acknowledged batch
reached, so a resume re-reads the stream — gzip cannot be seeked — but drops everything below
the mark without parsing it and re-inserts nothing. An interrupted swap is repaired rather than
restarted: `bit` was killed with 810,113 rows staged and the move half done, and the next run
finished it.

## On copyright and content

Same position as [`usenet`](../usenet/): these are posts by individuals, no licence was ever
granted, and the archive is a long-public record. Two differences from the UTZOO tapes worth
stating. This is recent enough that many authors are alive and findable. And it is a **complete
spool rather than a curated one** — it carries the spam, the flamewars and the adult discussion
groups exactly as the server received them; `sexzilla` is a 23 GB hierarchy.

## See also

- [`usenet`](../usenet/) — the UTZOO tapes, 1982–1991, where this picks up from
- [`enron`](../enron/) — the other large message corpus here
