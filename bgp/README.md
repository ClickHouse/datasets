# BGP — every route the internet's public collectors have seen, and every change behind it

Every route the internet's two public collector networks have recorded: the global routing table
as ~59 collectors' peers gave it to them, and every announcement and withdrawal behind it.

- Source: [RouteViews](https://archive.routeviews.org/) (University of Oregon, from 2001) and
  [RIPE RIS](https://data.ris.ripe.net/) (RIPE NCC, from **September 1999**)
- Coverage: see "Scope" below — this archive is larger than it can be loaded whole
- Updates: daily
- License: both archives are public and anonymous. RouteViews asks to be acknowledged; RIPE NCC
  publishes RIS under its terms of use.

## Tables

| Table | Description |
|---|---|
| `bgp_ribs` | the routing table: one row per prefix per peer per daily snapshot |
| `bgp_updates` | every announcement and withdrawal, timestamped to the microsecond |
| `bgp_collectors` | which collectors exist, who runs them, and what the archive holds |
| `bgp_files` | the load ledger, one row per collector-day |

## The redundancy is the data

A collector keeps what *every one of its peers* said, separately. One snapshot of `route-views2`
is **18,942,689 rows for 1,121,794 prefixes** — about seventeen views of each. That is not
duplication to be collapsed: disagreement between peers is the only thing that makes a hijack, a
route leak or a partition visible at all. Collapsing to one row per prefix throws away the
dataset's entire reason for existing — and if that is what you want,
[`caida_prefix2as`](../caida/) has already done it properly.

```sql
-- The peers that disagreed about who originates a prefix, on one day.
SELECT prefix_ip, prefix_length, origin_asn, count() AS peers_saying_so
FROM datasets.bgp_ribs
WHERE snapshot_time = '2026-09-01 00:00:00' AND collector = 'route-views2'
GROUP BY prefix_ip, prefix_length, origin_asn
HAVING (SELECT 1) = 1
ORDER BY prefix_ip, peers_saying_so DESC
LIMIT 50;
```

## Scope: what is loaded, and why not all of it

The full archive cannot be loaded. Measured on `route-views2`, 2026-09-01:

| | size | rows | decode |
|---|---|---|---|
| one RIB snapshot | 82 MB `.bz2` | 18,942,689 | 65 s |
| one 15-minute updates file | 1.5 MB `.bz2` | 256,742 | 0.8 s |

That is ~19 M rows per collector-day of RIBs and ~25 M per collector-day of updates. Across ~59
collectors and 27 years, *every update of every collector* is tens of trillions of rows. So the
defaults are the most of this archive that can actually finish, and every one of them is an
environment variable:

| | default | why |
|---|---|---|
| `ribs` | **one snapshot a day, every collector, the whole archive** | RouteViews writes a RIB every two hours and RIS every eight; twelve copies of a table that moved by a fraction of a percent is not twelve times the information |
| `updates` | **full fidelity, `route-views2` and `rrc00` only** | the two longest-running collectors, one per project, back to 2001.10 and 1999.09 |

Widening `updates` to every collector multiplies it by about fifty. Do it deliberately:

```sh
BGP_UPDATE_COLLECTORS="$(./bgp/populate/run.sh --collectors)" ./bgp/populate/run.sh
BGP_RIB_COLLECTORS="route-views2" BGP_FROM=2020-01-01 ./bgp/populate/run.sh   # or narrow it
```

Work is ordered `ribs` before `updates`, and oldest day first within a kind, so an interrupted run
leaves a complete history of what it reached rather than a scattering of recent days.

## ClickHouse cannot read MRT

The archives are MRT, a binary format with no reader in ClickHouse. The loader decodes with
`bgpdump` (libbgpdump, in Ubuntu) and pipes its machine-readable output straight into the insert
through a FIFO, so the decode and the parse run at the same time and nothing uncompressed ever
touches the disk.

Two things about `bgpdump` that cost an hour each:

- **It takes exactly one input file.** Handed several it prints its usage to stderr and exits,
  which from the other end of the pipe is indistinguishable from a day that decoded to nothing —
  a failed insert with no error of its own. A day of updates is 96 files for a RouteViews
  collector and 288 for a RIS one, so they are decoded in a loop into one FIFO.
- **The FIFO must not live in the directory being decoded**, or the glob includes it and the
  decoder sits down to read its own output.

Its output is pipe-separated; the pipes become tabs before ClickHouse sees them, because no field
it emits contains a tab while AS paths and communities are full of spaces and colons, and the TSV
reader is much faster than splitting strings in SQL at this volume.

## Reading the columns

`as_path` is the sequence as it was received. **AS_SET segments** — the `{65001,65002}` braces in
the source — are flattened into the path in the order `bgpdump` prints them, so an AS can appear
twice and `length(as_path)` is a hop count only approximately. The origin is the last element and
is also materialised as `origin_asn`, because asking "who announced this" should not require an
array subscript on hundreds of billions of rows.

A **withdrawal** carries nothing but the prefix — no path, no next hop, no communities — because
that is all the protocol sends. Those columns are empty rather than null for `W` rows: the
distinction between "withdrawn" and "path unknown" already lives in `kind`.

## Why the sort key leads with the prefix

The question this dataset exists for is *what was the routing for this address, and when did it
change*. Time comes second — and a time range still prunes well, because a part is one
collector's one day, so the part-level minimum and maximum of the timestamp exclude the parts that
cannot contain the range even though the primary key is not time-ordered.

## Example queries

See [`queries/`](queries/).
