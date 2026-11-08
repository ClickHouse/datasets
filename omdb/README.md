# OMDB — the Openmusic Database: 154 million songs, 31 million albums, 5.8 million artists

The Openmusic Database: metadata for 154 million songs, 31 million albums and 5.8 million artists —
the largest openly downloadable music database there is, and several times the size of MusicBrainz
or Discogs by track count. Where those two are catalogues built by editors, this one is assembled
from YouTube, so an artist is a channel, a playback is a video, and `views` is what that video had
when the dump was taken.

- Source: **<https://github.com/OatsCG/OMDB>**, by Charlie Giannis (OatsCG), to support
  [Openmusic-compatible servers](https://github.com/OatsCG/Openmusic-Server-Specs)
- Loaded here from `omdb_full_2026-03-16.tar`, a PostgreSQL 15 dump, mirrored at
  [archive.org/details/omdb_full_dataset_2026](https://archive.org/details/omdb_full_dataset_2026) —
  see *Getting the dump* below
- Licence: the repository is MIT. The data carries its own notice, quoted in full:

  > The OMDB is for research purposes only. Public use of the database is permitted, however it is
  > your responsibility to ensure that copyright laws for your country are followed. Failure to do
  > so may result in legal pursuit by the owners of the content you are infringing on. Research your
  > country's copyright laws before proceeding.

- Updates: none. The dump is a snapshot; the author republishes one every few months.

## Tables

| Table | Rows | What one row is |
|---|---|---|
| [`omdb_tracks`](omdb_tracks.sql) | 154 M | a song: title, album, runtime, YouTube plays |
| [`omdb_playbacks`](omdb_playbacks.sql) | 154 M | where a song can be heard — the YouTube audio and video ids |
| [`omdb_artist_track`](omdb_artist_track.sql) | 159 M | who performed a song |
| [`omdb_albums`](omdb_albums.sql) | 31 M | an album, single or compilation |
| [`omdb_artists`](omdb_artists.sql) | 5.8 M | an artist, which is to say a YouTube channel |
| [`omdb_artist_album`](omdb_artist_album.sql) | 31 M | whose album it is |
| [`omdb_features_track`](omdb_features_track.sql) | millions | the featured credits, kept apart from the main one |
| [`omdb_album_relation`](omdb_album_relation.sql) | millions | a deluxe edition and the album it extends |

The ids are opaque strings, except for artists: an artist's id is its YouTube channel id, the `UC...`
you see in a channel URL.

## What is not here

The dump's `tracks` table carries seven more columns than this one: `titletrgm`, `albumtrgm`,
`artiststrgm` and four `tsvector`s. They are PostgreSQL's own search indexes, derived from the
titles sitting next to them, and they are **five sixths of the 60 GB** that table occupies in the
dump. ClickHouse searches text its own way, so they are dropped rather than carried across.

## Getting the dump

OMDB is published through personal OneDrive links that the author rotates every few months, and the
ones in the repository carried an expiry of 31 May 2026. There are no GitHub releases. So the copy
this dataset is built from is the one on the Internet Archive:

**<https://archive.org/details/omdb_full_dataset_2026>** — `fulldb/omdb_full_2026-03-16.tar`,
86,184,780,800 bytes, md5 `05781d2bc2f0a25f08bdd9d2038e4575`, which the item's own `checksums.txt`
corroborates. It serves byte ranges, so the download resumes.

The loader fetches it there if it is not already on disk, and `OMDB_TAR` points at a copy you
already have:

```bash
./omdb/populate/run.sh                                  # fetches the 86 GB if needed
OMDB_TAR=~/omdb_full_2026-03-16.tar ./omdb/populate/run.sh   # or use a local copy
```

Worth running on a copy that came from anywhere else. The tar this dataset was first built from was
the right length to the byte and still had sixteen bytes of rubbish in it, which is the kind of thing
a size check cannot see — it reads all 86 GB, so it is not part of loading:

```bash
source lib/common.sh && source omdb/lib.sh && omdb_verify
```

## How it loads

No PostgreSQL is involved. `pg_dump`'s tar format stores each table as a plain `COPY` text file
inside the archive — tab separated, `\N` for null, backslash escapes — which is byte for byte what
ClickHouse calls TSV. So each table is one `tar xO` piped into an `INSERT`, and `tar` seeks to the
member it wants rather than reading the 86 GB in front of it. The whole database loads in minutes.

Two details the format demands: each member ends with COPY's `\.` end-of-data marker, which is
stripped from the stream rather than tolerated as a bad row; and the mapping from table to member
file is read out of the archive's own `restore.sql`, so the loader works on the lite dump and on
whatever the next full dump numbers its members.

## Attach

```sql
-- the whole collection (see the top-level README for the disk configuration)
ATTACH DATABASE datasets UUID 'e053c139-f7b8-4c82-acb7-6b259c5b19e8' ENGINE = Atomic
SETTINGS disk = 'datasets', lazy_load_tables = true;
```

or a single table with `./attach.sh table omdb_tracks`.

## Example queries

See [`queries/`](queries/).
