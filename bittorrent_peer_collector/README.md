# BitTorrent Peer Collector — one swarm, five vantage points, once a second for a day

A single popular torrent (a release of the film *Deadpool*) watched for 25 hours on 9–10 May 2016.
Every second, the collector sent an announce request to each of the torrent's four working trackers
and a peer lookup to the Mainline DHT through `router.bittorrent.com`. Every reply is here: 450,067
of them, with the swarm size each tracker reported and the peers each source handed out — 92 million
peer entries naming 232,205 distinct peers. Collected by Andri Lareida, Tobias Hoßfeld and Burkhard
Stiller at the University of Zurich's
[Communication Systems Group](https://www.csg.uzh.ch/en/publications/data/peercollector.html).

- Source: [`btpc20160509.zip`](http://files.ifi.uzh.ch/CSG/research/viola/btpc20160509.zip) —
  five tab-separated files, 671 MB zipped, 1.9 GB unpacked
- Coverage: 2016-05-09 08:05:49 to 2016-05-10 09:08:43 UTC, one torrent
- Updates: none — a finished measurement (see [`update/README.md`](update/README.md))
- License: none stated; cite as asked — see [License and attribution](#license-and-attribution)

## Tables

| Table | Rows | Description |
|---|---|---|
| `bittorrent_peer_collector_replies` | 450,067 | one reply from one source: when, seeders/leechers/total for a tracker, and the peers returned |

| `source` | Replies | Peers per reply | Distinct peers |
|---|---|---|---|
| `router.bittorrent.com` (DHT) | 90,094 | 822 on average, up to 2,172 | 204,635 |
| `tracker.opentrackr.org` | 89,816 | 50 | 91,888 |
| `tracker.baravik.org` | 90,069 | 50 | 58,417 |
| `tracker1.wasabii.com.tw` | 90,060 | 50 | 57,695 |
| `mgtracker.org` | 90,028 | 50 | 45,419 |

## Things to know

- **Peers are tokens, not addresses.** The source replaced each IP address with a 64-bit number
  "to prevent identification of individual users while still maintaining the uniqueness of the IP
  address". The same address has the same token across replies and across sources: 75,373 peers
  appear in both the DHT and a tracker. Ports are not in the data.
- **A tracker answers with at most 50 peers**, chosen by the tracker, so seeing the whole swarm
  takes many requests (see [`queries/02_discovery_curve.sql`](queries/02_discovery_curve.sql)). The
  DHT returns hundreds per lookup and revealed 2.2 times as many peers as the best tracker. 129,262
  peers were found only through the DHT.
- **The trackers disagree on the swarm's size.** On the same second, `tracker.opentrackr.org`
  counted about 11,000 seeders and `mgtracker.org` about 3,000. Each tracker knows only the peers
  that announce to it. `total` is always `seeders + leechers`.
- **DHT replies have no counts.** `seeders`, `leechers` and `total` are NULL where `is_dht`.
- **`request` is the collector's own sequence number**, shared by all sources: odd numbers went to
  the trackers, even ones to the DHT. Times are the reply's arrival, in milliseconds.

## How it is loaded

[`populate/run.sh`](populate/run.sh) downloads the zip and checks its size. clickhouse-local reads
each line, splits it on tabs and converts every field with a function that throws on anything but an
integer. The load goes through a staging table, which must hold every one of the 450,067 lines and
no tracker reply whose total is not seeders + leechers. It takes about a minute.

## License and attribution

The page states no licence. It asks that the data be cited as:

> The BitTorrent Peer Collector Data Set, Andri Lareida, Tobias Hoßfeld and Burkhard Stiller,
> http://www.csg.uzh.ch/publications/data/peercollector.html

Changes made here: the five files are one table with a `source` column, and the variable-length
peer lists are arrays.

## See also

- [`bittorrent_user_activity`](../bittorrent_user_activity/) — 56,000 torrents and 3.6 million
  peers followed for six weeks in 2008
- [`magnetdb`](../magnetdb/) — 28.6 million torrents found in the DHT, 2018–2024
