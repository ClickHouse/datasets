# tor_metrics — every Tor relay, every hour, since 2007

The Tor network's public record of itself, from the Tor Project's
[CollecTor](https://collector.torproject.org/): every hourly network consensus since October 2007
with every relay in it (about 1.1 billion relay-hours), every server descriptor relays have
published since December 2005 (platform, operating system, operator contact, declared family,
bandwidth, exit policy), and the TorDNSEL exit lists since February 2010 - the addresses Tor
traffic was actually seen leaving from, which is what services use to recognise Tor users.

- Source: [collector.torproject.org/archive/](https://collector.torproject.org/archive/), one
  `.tar.xz` per descriptor type per month; format documentation at
  [metrics.torproject.org/collector.html](https://metrics.torproject.org/collector.html) and the
  [Tor directory protocol specification](https://spec.torproject.org/dir-spec/)
- Licence: **CC0 1.0**. In the Tor Metrics site's words
  ([metrics.torproject.org](https://metrics.torproject.org/)): "Data on this site is freely
  available under a CC0 no copyright declaration: To the extent possible under law, the Tor
  Project has waived all copyright and related or neighboring rights in the data." (The site's
  graphs, which are not reproduced here, are CC BY 3.0 US.) "Tor" and the onion logo are
  trademarks of The Tor Project, Inc.
- Updates: daily. CollecTor re-issues the current month's archives once a day, so the tables are
  at most a day and a half behind the network.

## Tables

| Table | Rows | Description |
|---|---|---|
| `tor_consensus_entries` | ~1.1 B | One per relay per hourly consensus: identity, address, ports, flags, version, bandwidth weight, exit policy summary |
| `tor_consensuses` | ~166 K | One per hourly consensus: method, recommended versions, network parameters, bandwidth weights, relay count |
| `tor_server_descriptors` | ~70-110 M | One per descriptor a relay published: platform, OS, contact, family, bandwidth, uptime, full exit policy |
| `tor_exit_lists` | ~250-350 M | One per exit address per hourly TorDNSEL list |
| `tor_archives` | ~700 per load | The load ledger: which CollecTor archive, its Last-Modified, files, rows |

Row counts are estimates from the archive sizes and two fully parsed months of each type; the
table will be updated with `lib/list-datasets.sh` after the first load.

## Reading it

**A fingerprint is a relay; a nickname is not.** `fingerprint` is the SHA-1 of the relay's
identity key, 40 upper-case hex digits, stable for the life of the relay and the key to join
everything here. Nicknames are self-chosen and thousands of relays share `Unnamed` or similar.

**The consensus is what clients saw.** A relay in a consensus could be chosen by clients for that
hour; one that is not was not in use, whatever it was doing. Averaging over the hourly consensuses
of a month gives the typical size of the network
([queries/01](queries/01_network_size.sql)): 2,306 relays in March 2008, 9,160 in October 2026.

**The descriptor is what the relay said.** Server descriptors are self-reported - platform,
contact, family, bandwidth - and a relay publishes one every 18 hours or whenever something
changes, so a relay has many. `tor_consensus_entries.descriptor_digest` names the exact descriptor
the authorities used for each entry, and joins to `tor_server_descriptors.descriptor_digest`
(99.9% of October 2026's entries find theirs; the rest were published in an earlier month).

**Exit lists are observations, not claims.** The consensus gives the address of a relay's OR
port. TorDNSEL connects out through each exit and records the address the connection arrives
from, which differs for relays behind NAT or with separate outbound addresses
([queries/03](queries/03_exits_leaving_from_elsewhere.sql)). The lists are hourly full
snapshots, so one measurement is repeated in every list until it is redone; `exit_address_time`
is when it was made.

**Bandwidth units differ.** `tor_consensus_entries.bandwidth` is a consensus weight in units of
roughly kilobytes per second, as measured by the bandwidth authorities (unless `unmeasured`);
`tor_server_descriptors.bandwidth_*` are bytes per second as the relay configured or observed
them.

**Flags.** `Running` and `Valid` are on every usable relay. `Guard` relays may be a client's
first hop and `Exit` relays its last; `Stable` and `Fast` gate both. `BadExit` marks an exit the
authorities caught misbehaving - clients never exit through it
([queries/04](queries/04_bad_exits.sql)). `HSDir` relays store onion-service descriptors.
`MiddleOnly` (2023-) restricts a relay to the middle position.

**History has gaps.** CollecTor has no server descriptors for 2006-01, and a few hourly
consensuses are missing in most months (738 of 744 in October 2026). Fields arrived with newer
consensus methods: the earliest consensuses (March 2008, method 2) have no "w" lines, so
`bandwidth` is NULL, no IPv6 `or_addresses` and no `protocols`; `bandwidth_weights` and
`shared_rand_current` are empty until their methods were adopted. Even recently, some
consensuses carry no bandwidth-weights line (35 of 641 in November 2026, all consensus method
38), and a few relays send no version line.

## How the load works

One unit of work is one monthly archive of one type, 683 archives in all (230 consensus, 251
server-descriptor, 202 exit-list; 59 GB of xz). Each is downloaded, streamed through
`xz -dc | python3 -I tar2tsv.py` - one TSV line per file in the archive, or per complete server
descriptor - into clickhouse-local,
which parses the descriptor text in SQL, and staged in a table of its own. The staged counts are
checked against the archive (every consensus file and every complete server descriptor is one row; every
relay a consensus lists is one entry; every exit list is one `list_time`) before anything moves
into the tables readers see. Nothing is unpacked to disk.

If the target has nothing in the staged time window the staging table is moved in whole;
otherwise only the rows whose natural key the target does not have are inserted. That second path
is the daily update - CollecTor re-issues the current month's archive every day and rewrites the
previous one a few days into the next month - and it is also needed during the backfill, because
a recent server-descriptor archive holds descriptors by the month they were collected rather than
published: 5.5% of the 2026-10 archive was published in September or November, so neighbouring
archives overlap, and a descriptor in both is kept once. Re-running a unit therefore adds
nothing, and a crash between the load and the ledger row costs a repeated download, not a double
count.

Six source traps, all handled:

- A server-descriptor file does not always hold exactly one descriptor. Each file is cut at its
  lines starting `router `, and every piece that carries a signature block is one row, ending at
  that block (CollecTor's `@type` and `@downloaded-at` annotations around it are dropped). Three
  shapes need this:
  - Spliced files: the head of one descriptor, cut off mid-line, then `@uploaded-at` / `@source`,
    then a second, complete descriptor (193 of 612,066 files in 2016-09, e.g.
    `bandwidth 10023553@uploaded-at 2016-09-15 09:05:15`; 125 more in 2016-10..2026-11). The
    head's full text is not in the archive. The file name is the head's digest, so for these rows
    `descriptor_digest` differs from the file name.
  - Concatenated files: one file in 2026-04 is 2.0 GB of 320,861 complete descriptors, all of
    them rows (138,468 distinct; 39,208 are in no other file).
  - Truncated files: 65 files in 2026-04 end before their signature and give no row.

  Pieces without a signature are dropped; a load stops if they exceed 1% of an archive's files.
  So `file` is not a unique key, and `bytes` is the length of the descriptor, not of the file.

- Some archives contain zero-byte files: 32 of 827,997 in server-descriptors-2015-11. They hold
  no descriptor and are skipped; `tor_archives.files` counts the members with content. A load
  stops if empty members exceed 1% of an archive.
- Timestamps are specified as `YYYY-MM-DD HH:MM:SS`, but one relay (`ordb1`, Tor 0.2.3.25)
  published 19 descriptors in July 2013 with milliseconds (`published 2013-07-18 11:42:04.993`).
  A trailing fraction is dropped from every timestamp before a strict parse.
- Some of CollecTor's consensus copies are truncated, with no footer and no signatures:
  2020-11-23 06:00 (868 KB, ends after a complete line, 2,300 relays) and 2026-01-29 10:00
  (61 KB, ends in the middle of its 137th "r" line). Such a file is cut back to its last complete
  line and the relays that remain are kept, so a partial line is never parsed: 2026-01-29 10:00
  keeps 136 relays. An entry whose later lines were cut off keeps those fields empty (the last
  relay of 2020-11-23 has no exit policy summary). `signatures = 0` marks these consensuses;
  filter `WHERE signatures > 0` in `tor_consensuses` to exclude them.
- A server-descriptor archive can hold one descriptor twice, as two files that differ only by a
  trailing blank line (348 of 511,142 in 2026-10). The digest is computed from the descriptor
  text, not taken from the file name, so the copies collapse to one row.
- CollecTor named descriptor files by their SHA-1 digest in older archives (2005-12, 2008-03)
  and by the SHA-256 of the whole file in recent ones (2026-10). `descriptor_digest` is recomputed (SHA-1 from "router " through
  "router-signature") for every row - it matched the file name for all 168,353 SHA-1-named files
  tested - and `fingerprint` is the SHA-1 of the relay's signing key, which matched every
  `fingerprint` line tested.

Parsing speed, measured on this machine: a recent month of consensuses (2.6 GB of text, 6.8 M
entries) in about 15 seconds, a month of server descriptors (511,142) in 40 seconds, a month of
exit lists in 8. The whole history is roughly two hours of parsing; the load as a whole is
dominated by the per-archive swaps on the bucket and should take most of a day.

## Not loaded

Each of these is in CollecTor and could be added as another type in `lib.sh`; they were left out
for size or because they add little to what is here, not for licence reasons (all CC0):

- **Votes** (`relay-descriptors/votes`, 74.7 GB xz): each authority's vote before the consensus,
  nine times the rows of `tor_consensus_entries` (about 10 billion) with measured bandwidths per
  authority. The consensus is their outcome.
- **Extra-info descriptors** (`relay-descriptors/extra-infos`, 51 GB xz, 2007-08-): per-relay
  statistics - bytes read and written, directory requests by country, exit traffic by port,
  onion-service statistics. The most interesting of the remaining types; it needs its own schema
  of history arrays and per-country maps.
- **Microdescriptors** (3.2 GB, 2014-) and the microdesc-flavoured consensuses: the compact form
  clients download, derived from the same descriptors.
- **Bridge descriptors** (`bridge-descriptors/`, 43 GB): statuses, server and extra-info
  descriptors of unlisted bridges, sanitised (fingerprints hashed, addresses scrubbed). The
  statuses (3.3 GB) have the same line format as consensuses and would reuse that parser.
- **Bandwidth files** (29 GB, 2017-), **v2 statuses** (0.7 GB, 2005-2012), **OnionPerf/Torperf**
  measurements (12.4 GB), **web server logs** (`webstats`, 11 GB, 2015-2026), and the small
  bridge-pool, BridgeDB, Bridgestrap and Snowflake statistics.
- Keys and signatures in descriptors are not kept.
