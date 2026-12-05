# PPLive, 2007: a day of a peer-to-peer TV overlay

Every peer seen watching two PPLive TV channels over one day in January 2007, and the neighbour
lists those peers reported when probed. PPLive was the largest Chinese peer-to-peer IPTV network of
its time. Seven PlanetLab nodes crawled its overlay about every ten minutes for 24 hours. Two of them
also asked the peers they found who their partners were. The crawl was done by Long Vu at the
University of Illinois at Urbana-Champaign and is published by its
[Distributed Protocols Research Group](https://dprg.cs.uiuc.edu/downloads.php). It was also trace
T14'07 of the TU Delft Peer-to-Peer Trace Archive, which is no longer online.

- Source: two tarballs of plain-text files, one file per crawl, 83 MB gzipped, from
  [dprg.cs.uiuc.edu/traces/data](https://dprg.cs.uiuc.edu/traces/data)
- Coverage: 24 hours in January 2007, China time. The source gives no date.
- Updates: none, the crawl is finished (see [`update/README.md`](update/README.md))
- License: none stated, see [License and attribution](#license-and-attribution)

## Tables

| Table | Rows | Description |
|---|---|---|
| `pplive_snapshots` | 1,748,140 | one peer seen in one crawl of one channel |
| `pplive_partners` | 542,691 | one answer from a probed peer: its partner list at that moment |

Both tables are keyed by `channel`, `hour`, `minute` and `crawler`. A crawl is one crawler at one
minute. `pplive_partners.peer` and the ids in `partners` are the same kind of id as
`pplive_snapshots.peer`.

## Things to know

- **Peers are hashed.** The source replaced every host id with its SHA-1 hash, so a peer is a 40-hex
  string. The same peer has the same hash in both tables and both channels. Addresses are gone.
- **Times are a clock without a date.** `hour` and `minute` are China time (UTC+8), taken from the
  file names. The source says only that the crawl was in January 2007.
- **997 crawls per channel.** Each of the seven crawlers ran roughly every ten minutes, giving 41 or
  42 crawls per channel per hour (35 in hour 0). A crawl found between 161 and 1,976 peers in
  channel 1 (827 on average) and between 135 and 2,747 in channel 2 (926). Both channels are
  emptiest at 07:00. Channel 2 peaks at 19:00 with 2,105 peers a crawl; channel 1 is busiest in
  the evening and at midnight (1,472 a crawl in hour 0).
- **Most viewers come and go.** 40,077 distinct peers were seen in channel 1 and 45,985 in
  channel 2. 61% of channel 1's and 59% of channel 2's were seen in one hour only. Four peers in
  channel 2 were there in all 24 hours.
- **Only two crawlers probed partners**, `planetlab1.ls.fi.upm.es` and `planetlab-1.imperial.ac.uk`,
  in 286 crawls per channel. A probed peer was asked up to 15 times in a row (`response` 1 to 15,
  always without gaps). 4,975 peers in channel 1 and 5,578 in channel 2 answered at least once.
  17,404 of the 56,803 partner files are empty, for peers that never answered (behind NAT or a
  firewall, presumably). They have no rows.
- **Partner lists are capped.** A peer reported between 1 and 61 partners, 22 at the median. 0.68%
  of answers are exactly 61, which looks like a limit in the protocol rather than in the overlay.
  Between one answer and the next, a peer kept about 92% of its partners.
- **Partners reach beyond the snapshots.** The lists name 54,145 distinct peers. 24,793 of them never
  appear in any snapshot, and 98 probed (channel, peer) pairs are not in that channel's snapshots
  either: a crawl saw only part of the overlay.
- **`second` and `microsecond` are stored as written.** The source's README calls `second` the "time
  at which we crawl", but its values run from 0 to 74 and do not match the crawl minute.
  `microsecond` reaches about 4.29 billion, which looks like an unsigned wraparound. Neither is a
  timestamp. Order a probe sequence by `response`.

## How it is loaded

[`populate/run.sh`](populate/run.sh) downloads both tarballs and checks each against its published
byte size. They are unpacked into a directory of their own and must hold exactly 1,994 snapshot
files and 56,803 partner files. clickhouse-local reads every file. Each file name must match its
pattern, the hour directory must agree with the hour in the name, and each partner line must be a
well-formed `<peer response=… second=… microsecond=…>…</peer count=…>` whose `count` equals the
number of ids given. Anything else stops the load. Each table goes through a staging table that must
hold exactly the expected rows.

## License and attribution

The archive publishes the traces for research use and asks to be acknowledged, but states no
licence ("Copyright @ MONET 1997-2007"). Credit it as:

> Long Vu, Indranil Gupta, Jin Liang, Klara Nahrstedt. Measurement and Modeling of a Large-scale
> Overlay for Multimedia Streaming. QShine 2007. doi:10.1145/1577222.1577227

The extended version is "Understanding Overlay Characteristics of a Large-scale Peer-to-Peer IPTV
System", ACM TOMCCAP vol. 6, 2010.

Changes made here: one file per crawl became one row per peer (snapshots) or per answer
(partners); the channel, hour, minute, crawler and probed peer come from the file names.

## See also

- [`bittorrent_alluvion`](../bittorrent_alluvion/): two BitTorrent trackers' statistics pages,
  every half hour for seven weeks in 2003
- [`bittorrent_user_activity`](../bittorrent_user_activity/): six weeks of swarms from The Pirate
  Bay and Mininova, 2008
- [`gnutella`](../gnutella/): Gnutella crawls from the same trace archive
