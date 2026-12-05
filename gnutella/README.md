# Gnutella traces, 2004 — five weeks of everything one peer heard

A modified Gnutella client at the University of Leipzig logged every connection made to it and
every message it received, from 17 March to 23 April 2004: 22 million pings, 18 million pongs,
23 million queries and 15 million query hits, with the search strings, the files offered in reply
and the client software of the 641,336 peers that connected. The measurement peer also repeated every
query it received, to see what the network would answer. Recorded by Alexander Klemm, Christoph
Lindemann, Mary Vernon and Oliver Waldhorst for their IMC 2004 paper on query behaviour, and listed
as T12'04 in the TU Delft Peer-to-Peer Trace Archive.

- Source: 37 daily gzipped logs and a country map from `rvs.informatik.uni-leipzig.de`, which no
  longer serves them; loaded from the Internet Archive's copy of 12 June 2007
- Coverage: 17 March – 23 April 2004, 10:05 UTC to a cut a few hours later on each day, 20 April
  missing — **about 40% of the original survives** (see [Things to know](#things-to-know))
- Updates: none — the measurement is finished (see [`update/README.md`](update/README.md))
- License: none stated — see [License and attribution](#license-and-attribution)

## Tables

| Table | Rows | Description |
|---|---|---|
| `gnutella_events` | 81,602,977 | one connection, disconnection, ping, pong, query or query hit |
| `gnutella_ip_countries` | 3,840,053 | the country of each pseudonymised address |
| `gnutella_traces` | 37 | the daily files: how much of each survived, first and last event |
| `gnutella_malformed_lines` | 903 | the lines that are no single event, verbatim |

`gnutella_events.ip` and `.con` join to `gnutella_ip_countries.ip`; `gnutella_events.trace` to
`gnutella_traces.trace`.

| Event `type` | Rows | Columns besides time and `ip` |
|---|---|---|
| `CONNECT` | 1,663,136 | `port`, `up`, `mode`, `client` |
| `CLOSE` | 1,661,685 | — |
| `PING` | 22,198,211 | `guid`, `hops`, `ttl`, `payload`, `con` |
| `PONG` | 17,732,745 | the same, and `files`, `bytes`, `port` |
| `QUERY` | 23,427,221 | the same, and `speed`, `query`, `extension` |
| `HIT` | 14,919,979 | the same, and `port`, `speed`, `results`, `hits` |

## Things to know

- **Most of each day is lost.** The logger started a new file every day at 10:05 UTC. The archive
  stored only the first 100 MiB of each file, which is 23–59% of a day's gzip. So a day runs from
  10:05 to between 14:58 and 23:26 UTC; afternoons and evenings in Europe are covered, the night
  never is. Altogether 3.82 GB of the 9.67 GB published survives, 39.5%. Only the last file,
  23 April, is whole; it ends at 16:05, when the measurement stopped. The project page lists
  20 April, but the archive never captured it. `gnutella_traces` has the published and archived
  size of every file. A cut file ends in half a line, which is dropped.
- **Addresses are pseudonyms.** The authors replaced the network part of every address with a
  random network of the same class, consistently, keeping the host part. So two peers in one
  network stay in one network, but the addresses are not real. For geography use
  `gnutella_ip_countries`, made from the real addresses with MaxMind GeoLite Country (August 2006).
  209 codes, including GeoLite's `EU`, `AP` and `A1`; 10,114 addresses have an empty code because
  GeoLite could not place them. 71,765 of the 2,135,980 addresses in the events are not in the
  map: the private and reserved ranges, which were left unmapped, and the measurement peer itself,
  129.217.16.87.
- **Many queries are the measurement peer's own.** It re-sent every query it received, to collect
  the hits, and logged those too: 9,983,353 of the 23,427,221 queries come from 129.217.16.87.
  14,431,195 of the 14,919,979 query hits answer these. For queries as users sent them, filter
  that address out.
- **For pings and queries, `ip` is only the neighbour.** The protocol does not carry the
  originator's address, so the logger wrote the directly connected peer (`con`) in both places.
  Pongs and hits do carry it.
- **The data includes explicit content.** Search strings and shared file names are as users typed
  and named them in 2004, including pornographic ones.
- **Search strings and file names are raw bytes.** They are in whatever encoding the sender used.
  2,381,934 of the queries are not valid UTF-8. 533,720 queries have an empty string; they search
  by hash, in `extension` (`urn:sha1:…`). The logger wrote quoted values without escaping, which
  is why a value cannot contain its own closing pattern (see How it is loaded).
- **GUIDs are not zero-padded.** The logger printed each of the 16 bytes as hex without leading
  zeros, so a `guid` is 16 to 32 digits long (70.3% are shorter than 32). It cannot be decoded
  back to bytes unambiguously. As written it still matches a hit to its query: all but 4,119 hits
  have the `guid` of a logged query.
- **`hits` can be shorter than `results`.** 1,118 query hits say they carry more results than
  the logger printed. None carries more. 87,273 query hits have a result without a SHA-1, written
  `-`.
- **Pong counts are whatever the peer claimed.** `files` and `bytes` (kilobytes, by the protocol)
  include absurd values up to 2³². More than half of the non-zero `bytes` (6,785,485 of
  12,514,183) are powers of two such as 1,048,576 and 2,097,152: ultrapeers marked their pongs this
  way, so these are flags, not sizes.
- **903 lines are not one event.** In each, a query hit's SHA1 field contains a whole other event
  (`SHA1:HIT 1082290755 GUID:…`), apparently a buffer fault in the logger. The same embedded event
  repeats up to 31 times. They are kept verbatim in `gnutella_malformed_lines`. Every other
  complete line is in `gnutella_events`, which the monitor checks per day.

## How it is loaded

[`populate/run.sh`](populate/run.sh) fetches the 37 archived files, the country map, the project
page and the trace documentation from the Wayback Machine. It checks each against the exact size
the archive holds; a cut file arrives with curl's partial-transfer error, which is expected. It
then takes each day's complete lines and parses them with
[`populate/parse.sql`](populate/parse.sql) in clickhouse-local.

Each event type has one fixed field order, and a line must match it exactly. A regular expression
cannot do this. The quoted values are unescaped raw bytes, and ClickHouse's UTF-8 regular
expressions don't match such bytes. So patterns match only the keys and numbers, and quoted values
are cut out by byte position. Every number goes through a conversion that throws on overflow.

The lines that don't match are kept verbatim. For every day, events plus malformed lines must equal
the day's complete lines. Everything goes through staging tables. The parse was checked by
rebuilding every event's line from the parsed columns: it matches the original byte for byte. The
load takes about ten minutes.

## License and attribution

The project page offered the traces for download but states no licence. Credit the paper:

> A. Klemm, C. Lindemann, M. K. Vernon and O. P. Waldhorst. Characterizing the Query Behavior in
> Peer-to-Peer File Sharing Systems. Proc. ACM Internet Measurement Conference (IMC 2004),
> Taormina, Italy, 55–67, 2004. Traces: University of Leipzig, Chair of Computer Networks and
> Distributed Systems, http://rvs.informatik.uni-leipzig.de/de/software/gnutella/ (archived copy
> of 12 June 2007).

Changes made here:
- the logs are parsed into typed columns, and the lines that are no single event are set apart;
- the partial last line of each cut file is dropped;
- 20 April is absent, because no copy of it is known.

## See also

- [`bittorrent_user_activity`](../bittorrent_user_activity/) — BitTorrent swarms from The Pirate
  Bay and Mininova, followed for six weeks in 2008
- [`bittorrent_peer_collector`](../bittorrent_peer_collector/) — one swarm watched from four
  trackers and the DHT, once a second for a day in 2016
- [`magnetdb`](../magnetdb/) — 28.6 million torrents found in the DHT, 2018–2024, with every file
