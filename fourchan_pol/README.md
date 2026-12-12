# 4chan /pol/ — 134.5 million posts, scored for toxicity and tagged for entities

*Raiders of the Lost Kek*: three and a half years of 4chan's Politically Incorrect board, June
2016 to November 2019, collected by researchers while the threads were still live and released
with a toxicity score and a named-entity list on every post. It is the standard corpus for
quantitative work on /pol/, and almost everything published about the board's influence on the
rest of the internet is computed from it.

- Source: [Zenodo 3606810](https://doi.org/10.5281/zenodo.3606810) — Papasavva, Zannettou, De
  Cristofaro, Stringhini and Blackburn, *Raiders of the Lost Kek: 3.5 Years of Augmented 4chan
  Posts from the Politically Incorrect Board*, **ICWSM 2020**
- Coverage: **3.3 million threads, 134.5 million posts**, 2016-06-30 to 2019-11-30
- Updates: none. The corpus is closed and the dataset was published in January 2020
- License: **CC BY 4.0** — reuse requires the citation below

```bibtex
@inproceedings{papasavva2020raiders,
  title     = {Raiders of the Lost Kek: 3.5 Years of Augmented 4chan Posts
               from the Politically Incorrect Board},
  author    = {Papasavva, Antonis and Zannettou, Savvas and De Cristofaro, Emiliano
               and Stringhini, Gianluca and Blackburn, Jeremy},
  booktitle = {14th International AAAI Conference on Web and Social Media (ICWSM)},
  year      = {2020}
}
```

## Tables

| Table | Rows | What it is |
|---|---|---|
| `fourchan_pol_posts` | 134.5 M | one post, with its text and **seven Perspective API scores** |
| `fourchan_pol_entities` | ~257 M | every named entity spaCy found, with its label and offsets |
| `fourchan_pol_threads` | 3.3 M | one thread, with 4chan's counters and the toxicity of its posts summarised |
| `fourchan_pol_chunks` | 15 | the loader's ledger |

`thread` joins all three. `no` is the post number and is unique across the board.

## What the text is

/pol/ is 4chan's "Politically Incorrect" board, and the corpus contains — in volume, not as an
aberration — racism, antisemitism, misogyny and calls for violence, mixed with the ordinary
noise of an anonymous imageboard. That is what the board is and it is why the dataset exists:
the research it supports is about radicalisation, hate speech, coordinated harassment and the
documented path from this board to mainstream platforms.

The seven Perspective columns are what make it workable at this size. They let the content be
measured and filtered rather than read. The distribution is a slope and a shelf rather than a
hump: 22% of posts score under 0.1 and 19.3% of the scored ones are above 0.8.

```sql
SELECT round(toxicity, 1) AS bucket, count()
FROM fourchan_pol_posts WHERE toxicity IS NOT NULL GROUP BY bucket ORDER BY bucket
```

Posts can also contain personal information about identifiable people, posted by third parties
without their consent. It is republished here unmodified, as the research community uses it and
as Zenodo serves it, and nothing has been added to make anyone easier to find.

## The scores are a classifier's opinion

Google's Perspective API returns seven values in [0, 1]: `toxicity`, `severe_toxicity`,
`inflammatory`, `profanity`, `insult`, `obscene`, `spam`. They are a model's estimate of how a
reader would perceive a comment, and the model has a published error profile: it over-scores
African American English, reclaimed slurs and discussion *about* bigotry, and under-scores the
coded and ironic language /pol/ specialises in — which is the point of coded language.

Treat a threshold as a sampling device, not a verdict. Comparing the distribution between two
groups of posts is sound; calling an individual post toxic because the number is 0.9 is not.

**2% of posts have no scores at all** and the columns are NULL rather than zero. Those are the
posts with an image and no comment — there was nothing to score. Reading the source's
`perspectives` key naively gives them zeros and drags every average down, which is the first
thing to check in anyone else's numbers.

## The entities, and a typo worth knowing about

The authors ran spaCy over every comment and kept the named entities with their character
offsets. The labels are the standard OntoNotes set; `NORP` — nationalities, religious and
political groups — is the one that matters on this board and is a third of the non-date
entities.

spaCy was trained on edited English and /pol/ is neither, so recall is poor and precision worse
on slang, deliberate misspellings and in-group vocabulary. An entity count here is a lower
bound on mentions.

**17% of posts spell the key `entitites`, with three t's.** It is a typo in the published
dataset; a post has one spelling or the other and never both, and a loader that reads only
`entities` drops a sixth of the corpus's entities without failing or warning. Both are read
here. If you are comparing counts against another copy of this dataset, that is likely to be
the difference.

`start` and `end` are offsets into the comment *as the model saw it* — after HTML entity
decoding — so they will not line up with `substring(com, ...)`.

## Everyone is anonymous, and the identifiers are smaller than they look

`name` is "Anonymous" on 97.7% of posts, and most of the rest is `Sage`, `SAGE` or `OP` —
conventions, not identities. `poster_id` is 4chan's per-thread hash: it identifies
one person **within one thread** and means nothing across threads, so counting distinct
`poster_id` over the corpus counts thread-participations, not people. `trip` is a self-chosen
tripcode and is the only identifier that persists, used by about 1% of posts.

`country` is the flag 4chan derived from the poster's IP and displayed on this board. The IP
itself was never published and is not here. `troll_country` is the joke flag, where the poster
picked one instead.

## What is not here

**The images.** /pol/ is an imageboard and a quarter of posts carried a file, but the dataset
has only the metadata — `filename`, `ext`, `fsize`, `md5`, `width`, `height`. 4chan deleted the
files years ago. `md5` is still useful: the same image reposted is the same hash.

**Anything after November 2019**, and anything deleted before the collector reached it.
Moderators remove posts continuously, so what is here is what survived long enough to be
captured — a sample biased towards what /pol/ tolerated.

**The rest of 4chan.** One board, 3.5 years. /pol/ is not 4chan and 4chan is not the internet.

## Threads are short and then they are gone

A /pol/ thread is bumped to the top of the board by each reply and falls off the last page when
it stops being replied to, usually within hours — `last_post - created` has a median under an
hour. `archived` marks the ones 4chan kept. The rest exist only because somebody was collecting
at the time, which is the point of the dataset.

`posts` is what the collector captured; `replies` and `images` are the counters 4chan reported,
and they disagree where a thread was still live when it was captured or where moderators deleted
posts in between.

## How it is loaded

One 22.4 GiB `.tar.zst` from Zenodo holding 113.9 GB of newline-delimited JSON, one whole
thread per line. Zenodo serves about 5 MB/s and caps the client rather than the connection —
four parallel range requests measured 1.1 MB/s each — so it is one stream for about eighty
minutes, resumable, with the MD5 from the record checked before anything is parsed.

The archive is never unpacked: `zstd -dc | tar -xOf -` streams the single member and `dd` cuts
line-aligned chunks of 8 GB, each read three times — posts, threads, entities — and deleted
before the next is cut.

## See also

- [`usenet`](../usenet/) and [`textusenet`](../textusenet/) — the same kind of corpus from
  thirty years earlier, with names attached
- [`hackernews`](../hackernews/), [`stackoverflow`](../stackoverflow/) — moderated forums, for
  contrast
- [`bluesky`](../bluesky/) — a current platform, with identities
- [`gdelt`](../gdelt/) — the news coverage that /pol/ was reacting to
