# BitTorrent user activity, 2008 — six weeks of swarms from The Pirate Bay and Mininova

Every torrent posted to The Pirate Bay's and Mininova's RSS feeds between 28 October and
9 December 2008, followed by instrumented BitTorrent clients until its swarm died: 14.6 million
tracker scrapes taken every three minutes, and 124 million readings of individual peers — their
client, country, transfer rates and how much of the file they had. Collected at Brown University
for the Graffiti Network project and published by [Andy Pavlo](https://www.cs.cmu.edu/~pavlo/datasets/torrent/).

- Source: eight CSV dumps of the crawler's MySQL tables, 2.6 GB gzipped, from
  [db.cs.cmu.edu/files/data/torrent](https://www.cs.cmu.edu/~pavlo/datasets/torrent/)
- Coverage: 28 October – 9 December 2008, with no data on 5 November or 11–16 November
- Updates: none — the measurement is finished (see [`update/README.md`](update/README.md))
- License: none stated — see [License and attribution](#license-and-attribution)

## Tables

| Table | Rows | Description |
|---|---|---|
| `bittorrent_user_activity_torrents` | 56,075 | a torrent picked up from a feed: site, category, name, info hash, status |
| `bittorrent_user_activity_trackers` | 2,019 | the trackers those torrents named |
| `bittorrent_user_activity_torrent_snapshots` | 14,557,461 | one scrape of one tracker for one torrent: seeders, leechers, the crawler's own view of the swarm |
| `bittorrent_user_activity_peers` | 3,570,587 | a peer the crawler connected to: first octet of its address, country, client |
| `bittorrent_user_activity_peer_snapshots` | 123,916,260 | one peer in one torrent snapshot: speeds, bytes exchanged, progress |

`torrent_snapshots.torrent_id` joins to `torrents.id` and `tracker_id` to `trackers.id`;
`peer_snapshots.torrent_snapshot_id` joins to `torrent_snapshots.id` and `peer_id` to `peers.id`.
Every id resolves.

## Things to know

- **Most torrents were never followed.** 34,447 torrents are `Invalid` (34,369 of them never
  checked), 5,761 `Ignore`, 15,456 `Dead` and 411 `Active` at the end. 14,885 have snapshots.
- **The largest swarms are fake.** The torrents with more than 100,000 peers are mostly aXXo
  "DvDrips" of films that were still in cinemas, such as *The Curious Case of Benjamin Button*, a
  month before its release. Throwaway trackers (`*.H1GHSP33D.info`, `*.d0ma1n.info`,
  `*.domainxxx.info`) announced them with near-identical counts around 135,000. This was the fake
  torrent spam of 2008, recorded faithfully. Filter on the tracker if you want real swarms.
- **Tracker counts can be missing.** `num_complete` is NULL on 28,179 scrapes and `num_incomplete`
  on 24,314, where the tracker did not say (`None` in the source).
- **Addresses are anonymised by the source.** Only the first octet survives (`67.XXX.XXX.XXX`).
  The country is from the full address. The client is the peer's handshake signature, written as
  the source has it: µTorrent appears as both `&#181;Torrent 1.8.1` (HTML-escaped) and
  `uTorrent 1.8.1.0`.
- **Times have no zone.** The dumps have plain `YYYY-MM-DD hh:mm:ss` values from the collector's
  clock, which was probably US Eastern. They are stored as written, in `DateTime('UTC')` columns,
  so they display unchanged; don't read them as UTC.
- **The page's row count for torrents is out of date.** It says 36,075; the file has 56,075.
- **The crawler downloaded a little to look legitimate**, about 128 bytes/s, and reset itself every
  30 minutes. `total_download` and `total_upload` count only its own exchange with each peer.

## How it is loaded

[`populate/run.sh`](populate/run.sh) downloads the eight files and checks each against the byte size
it was published with. clickhouse-local then reads them as CSV with a typed schema, so a value that
does not parse is an error rather than a default. `None` becomes NULL where the source uses it, and
each table goes through a staging table that must hold exactly the expected rows. The load takes
about seven minutes.

## License and attribution

The page publishes the data openly for research but states no licence. Credit it as:

> Andy Pavlo et al. BitTorrent User Activity Traces (Graffiti Network Project, Brown University),
> 28 October – 9 December 2008. https://www.cs.cmu.edu/~pavlo/datasets/torrent/

Changes made here: the tables are renamed, typed, `None` is NULL, and the four peer-snapshot
files are one table.

## See also

- [`bittorrent_peer_collector`](../bittorrent_peer_collector/) — one swarm watched from four
  trackers and the DHT, once a second for a day in 2016
- [`magnetdb`](../magnetdb/) — 28.6 million torrents found in the DHT, 2018–2024, with every file
