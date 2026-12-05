# MagnetDB — 28.6 million torrents found in the BitTorrent DHT, 2018–2024, and every file in them

Every torrent a crawler pulled from the BitTorrent Mainline DHT between December 2018 and October
2024 — 28,606,694 of them — with the name, size and discovery time of each, and all 950,660,089
files inside: path, size, and for video files the release tags parsed from the file name (quality,
resolution, codec, season, episode, release group) and the IMDb title it best matches. Collected by
Scott Seidenberger, Noah Pursell and Anindya Maiti at the University of Oklahoma for
[MagnetDB: A Longitudinal Torrent Discovery Dataset with IMDb-Matched Movies and TV Shows](https://arxiv.org/abs/2501.09275)
(ICWSM 2025).

- Source: `magnetdb_public.sqlite3`, a 108 GiB SQLite database, distributed by BitTorrent through
  [Academic Torrents](https://academictorrents.com/details/1ce8202af7a500469177ed99de5cd9bf66078de0);
  documentation and samples on OSF, [doi:10.17605/OSF.IO/9EH47](https://doi.org/10.17605/OSF.IO/9EH47)
- Coverage: torrents first fetched from the DHT between 2019-01-01 and 2024-10-04 (the paper says
  the crawl began in December 2018)
- Updates: none yet — the authors plan a release a year (see [`update/README.md`](update/README.md))
- License: **CC BY 4.0** — see [License and attribution](#license-and-attribution)

## Tables

| Table | Rows | Description |
|---|---|---|
| `magnetdb_torrents` | 28,606,694 | a torrent: name, total size, when the crawler first saw it |
| `magnetdb_files` | 950,660,089 | a file in a torrent: path, size, parsed release tags, IMDb match |

`magnetdb_files.torrent_id` joins to `magnetdb_torrents.id`.

## Things to know

- **No info hashes, so no magnet links.** The authors withhold them from the public release on
  purpose ("we do not wish to make it easier for a nefarious actor to leverage MagnetDB to find
  pirated content") and give them to academic researchers on request. The SQLite file has an
  `info_hash` column, which the documentation calls a dummy value; it is left out here. You can
  study what is shared and how, but not fetch it.
- **This is what the DHT carried, and much of it is piracy.** The paper's focus is the supply of
  pirated films and TV. In the authors' words the dataset "also encompasses other legitimate and
  illegitimate torrents": everything people share over BitTorrent, adult content included.
- **The crawler is magnetico.** It joins the DHT, listens for the info hashes other nodes announce,
  and fetches each torrent's metadata (BEP 9) from a peer that has it. A torrent is here only if
  some peer announced it while the crawler was listening and one of them answered. The crawler ran
  with 93.7% uptime, and coverage is far from the whole DHT.
- **The release tags are guesses from file names.** The authors parsed the names of video files
  (by extension) into `quality`, `resolution`, `codec`, `season`, `episode`, `group`,
  `encoder`, `network` and the rest. Most are NULL for most files. `excess` holds the name parts the
  parser could not place, as a Python list literal.
- **Sizes come from the torrents, and a few are nonsense.** `magnetdb_torrents.total_size` adds up
  to 82.87 PB, as in the paper. File sizes are what each torrent declares: 4,038 files in 9 torrents
  claim more than 100 TB each, so summing `magnetdb_files.size` overflows UInt64. Use `total_size`
  for volumes, or `sum(toUInt128(size))`. In 221,880 torrents the files add up to less than
  `total_size`, since some files are missing, and in 61 to more.
- **IMDb matches have a score; use a threshold.** `movieMatchTitle`, `movieMatchTitleId` and
  `matchScore` are the best hit (Elasticsearch BM25) of the parsed title in an index of the IMDb
  non-commercial dataset.
  The authors publish files with `isVideo AND matchScore > 138` as their matched sample: 1,562,572
  files. 29,085,444 files have a match of some score.
- **Columns left out:** `info_hash` (see above). `n_seeders`, `n_leechers` and `updated_on` are
  NULL in every row, and `modified_on` always equals `discovered_on`; the loader checks both before
  dropping them. Also left out: the SQLite full-text index, the empty `processed_files` table, and
  `test_files`, a one-million-row test table with a subset of the `files` columns. `is_readme`,
  `content`, `container`, `garbage`, `group` and `website` are kept for future releases but are
  empty in every row of this one. The column `3d` is
  `three_d` here; every other name is the source's.
- **8,583,857 files (0.9%) have `encodingError`**: their names could not be parsed for tags.

## How it is loaded

[`populate/run.sh`](populate/run.sh) fetches the `.torrent` from OSF, checks its info hash, and
downloads the 26 GiB `.tar.zst` with aria2c, which verifies every 2 MiB piece against the torrent's
SHA-1 hashes. It then unpacks the 108 GiB database. clickhouse-local reads each table through
`sqlite()` in one pass, casting with functions that throw on a negative size, an id out of range or
a flag other than 0/1. Each table goes through a staging table that must hold the documented row
count. The files table is the slow part: magnetico wrote torrents and files interleaved, so reading
either means reading most of the file.

## License and attribution

The authors publish MagnetDB under the
[Creative Commons Attribution 4.0 International](https://creativecommons.org/licenses/by/4.0/)
license. The IMDb titles and ids in `movieMatchTitle` / `movieMatchTitleId` were matched against
the IMDb non-commercial datasets. Cite it as:

> Scott Seidenberger, Noah Pursell and Anindya Maiti. MagnetDB: A Longitudinal Torrent Discovery
> Dataset with IMDb-Matched Movies and TV Shows. In *Proceedings of the International AAAI
> Conference on Web and Social Media (ICWSM)*, 2025. Data: [doi:10.17605/OSF.IO/9EH47](https://doi.org/10.17605/OSF.IO/9EH47)

Changes made here: the tables are converted from SQLite to ClickHouse and renamed; the dummy info
hash and the always-empty columns are dropped; flags are booleans and discovery times are
timestamps.

## See also

- [`bittorrent_user_activity`](../bittorrent_user_activity/) — the demand side ten years
  earlier: 56,000 torrents from The Pirate Bay and Mininova and the peers that downloaded them
- [`bittorrent_peer_collector`](../bittorrent_peer_collector/) — one swarm watched through four
  trackers and the DHT for a day
