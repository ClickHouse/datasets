# BitTorrent in 2003 — two trackers' statistics pages, every half hour for seven weeks

The statistics pages of two early BitTorrent trackers, alluvion.org and crapness.com, saved every 30
minutes from 23 October to 10 December 2003: the torrent list with its seeder and leecher counts, and
for every torrent, every peer, with how much it had downloaded and uploaded and how long it had been
connected. That is 2,248 snapshots, 10.5 million peer readings and 417,166 download sessions over
2,429 torrents. Collected by Anthony Bellissimo, Brian N. Levine and Prashant Shenoy at UMass
Amherst for [Exploring the Use of BitTorrent as the Basis for a Large Trace Repository](https://lass.cs.umass.edu/papers/pdf/TR04-41.pdf)
(UMass TR04-41, 2004), and published in the [UMass Trace Repository](https://traces.cs.umass.edu/docs/traces/network/).
It is trace T11'03 of the TU Delft Peer-to-Peer Trace Archive, which is no longer online.

- Source: three CD images, `chunk1.iso` to `chunk3.iso`, 2.1 GB, of half-hourly wget mirrors
- Coverage: 2003-10-23 12:39 to 2003-12-10 11:30 (US Eastern), two trackers
- Updates: none — the measurement is finished (see [`update/README.md`](update/README.md))
- License: **CC BY 4.0** — see [License and attribution](#license-and-attribution)

## Tables

| Table | Rows | Description |
|---|---|---|
| `bittorrent_alluvion_listings` | 1,103,192 | one torrent in one snapshot of a tracker's torrent list: size, registration time, seeders, leechers |
| `bittorrent_alluvion_sessions` | 10,540,156 | one peer of one torrent in one snapshot: remaining, downloaded, uploaded, time connected |
| `bittorrent_alluvion_pages` | 24,370 | the accounting: pages saved per snapshot, rows parsed, and pages that held no data and why |

| `tracker` | Listing rows | Session readings | Torrents | Sessions |
|---|---|---|---|---|
| `alluvion` | 619,456 | 5,754,867 | 1,549 | 267,556 |
| `crapness` | 483,736 | 4,785,289 | 906 | 149,611 |

A session is one `(info_hash, peer_id)`: a client picks a new peer id each time it starts.
`sessions` joins to `listings` on `(tracker, snapshot, info_hash)`.

## Things to know

- **The paper describes more than the images hold.** TR04-41 reports 845,014 sessions over 4,387
  torrents from 27 October 2003 to 16 January 2004. The published images run from 23 October to
  10 December 2003, so this trace has
  417,166 sessions over 2,429 torrents.
- **Peer pages were saved on the hour only.** `ipid`, the tracker's hash of the peer's IP address,
  is on each peer's own page. wget fetched those only in the snapshots taken on the hour, so `ipid` is
  NULL in every half-hour snapshot. On the hour it is there for 98% of alluvion readings and 95% of
  crapness ones; crapness pages carry it from late October. With `ipid` you can follow one address
  across sessions and torrents: 39,887 addresses on alluvion and 25,466 on crapness.
- **Two clocks, and one of them jumps.** `snapshot` is the collector's clock (US Eastern), from the
  snapshot's file name. `server_time` and `uploaded` are each tracker's own clock as printed on the
  page, stored as written. crapness.com's clock matches the collector's. alluvion.org's ran 4 hours
  ahead (UTC) until daylight saving ended, 5 hours ahead until the afternoon of 30 October, and
  about an hour behind from then on. Use `snapshot` to line things up. A snapshot's pages were not
  always saved at once: the one started at 2003-11-01 00:00 was served at 11:07.
- **Negative connection times.** 178 readings have `connected` below zero, where a tracker's clock
  went back: crapness on 26 October and alluvion from 30 October to 3 November.
- **Byte figures are rounded.** The pages print sizes as `653.55 MB`, so every byte column carries
  that page's rounding: two decimals of whatever unit it chose.
- **Some pages held nothing.** The trackers were live, and pages failed as they were saved: a peer
  gone by the time wget asked (38,343 peer pages), PHP errors (25,423, almost all on alluvion when
  its IP hashing broke in November), database outages (409), truncated downloads (5), and 2 pages
  corrupted mid-stream. Each is skipped whole and counted in `bittorrent_alluvion_pages` by kind;
  `index` is missing from 63 alluvion and 52 crapness snapshots.
- **Torrent names are not in the pages** — only info hashes and sizes.
- **Peer ids name the client.** 39% of sessions used the original client (twelve zero bytes), about
  40% Shadow's experimental client, and about 12% Azureus; see [`queries/03_clients.sql`](queries/03_clients.sql).

## How it is loaded

[`populate/run.sh`](populate/run.sh) downloads the three images and checks their sizes. It takes the
2,248 snapshot tarballs out of them with 7z, and [`parse.py`](parse.py) reads every page straight
out of the tarballs: the torrent list, each torrent's peer table, and each peer page's `ipid`. A
page that is empty, says the peer or torrent is gone, shows a PHP or database error, or lacks its
closing server time is counted and skipped. Anything else that does not parse — an unknown size
unit, a malformed time, a row of the wrong shape — skips that page whole and is listed in
`parsed/malformed.tsv`; there were 2. Each table goes through a staging table that must hold exactly
the rows the parse was measured to produce. The whole load is about five minutes.

## License and attribution

The UMass Trace Repository publishes its traces under the
[Creative Commons Attribution 4.0 International](https://creativecommons.org/licenses/by/4.0/)
license. Cite:

> Anthony Bellissimo, Brian N. Levine and Prashant Shenoy. Exploring the Use of BitTorrent as the
> Basis for a Large Trace Repository. University of Massachusetts Amherst, Technical Report 04-41,
> 2004. Data: UMass Trace Repository, https://traces.cs.umass.edu/docs/traces/network/

Changes made here: the HTML pages are parsed into tables; sizes are converted to bytes and
durations to seconds; times are stored as printed.

## See also

- [`bittorrent_user_activity`](../bittorrent_user_activity/) — The Pirate Bay and Mininova five
  years later, with per-peer transfer rates
- [`bittorrent_peer_collector`](../bittorrent_peer_collector/) — one swarm from four trackers and
  the DHT, 2016
- [`magnetdb`](../magnetdb/) — 28.6 million torrents found in the DHT, 2018–2024
