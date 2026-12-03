# Internet Census 2012 — one scan of the whole IPv4 address space, 265 billion records

One scan of the entire IPv4 address space, taken between March and December 2012: 265 billion
records covering pings, reverse DNS, open ports, service banners, OS fingerprints and traceroutes for
every address that answered anything. Nothing quite like it exists for that era of the Internet, and
nothing quite like it is likely to exist again.

## How it was taken, and why that matters

The census was not taken by a research group with an ethics board. An anonymous author scanned the
Internet for devices whose telnet port accepted `root:root`, `admin:admin` or an empty password,
found around 420,000 of them — home routers, printers, cameras, set-top boxes — and uploaded a
scanner binary to each one. That collection of compromised devices, which the author named the
**Carna botnet**, did the scanning. It is unauthorised access to several hundred thousand computers,
which is a crime in most jurisdictions, and the machines were used without their owners' knowledge.

The data is published under CC0 and has been mirrored widely, including by the Internet Archive. It
is here because it is a unique historical record and because it is already public everywhere. Whether
to *use* data obtained this way is a real question with a real literature — Dittrich, Carpenter and
Karir, "Should Internet Researchers Use Ill-Gotten Information?" (Science and Engineering Ethics,
2015), and an ethical examination of this dataset in particular in IEEE Technology and Society
Magazine — and some venues and researchers decline to. That is a decision for whoever queries it,
which is why this paragraph is near the top rather than in a footnote.

Take the measurements themselves with the same care. Thomas Krenc, Oliver Hohlfeld and Anja Feldmann
assessed them in ACM SIGCOMM CCR 44(3), July 2014, and found that the address space was not probed
evenly, that timestamps are misaligned between components, and that scans of the same space overlap,
so a clean single census cannot be extracted from it. There is also almost no metadata about how any
given measurement was made. It is a vast and irreplaceable sample; it is not a careful survey.

- Source: <https://census2012.sourceforge.net/>. The census ships as a torrent of 244,428 ZPAQ files,
  609 GB packed and 9.7 TB unpacked; this takes them from the Internet Archive's copy
  (`archive.org/details/Carna_Internet_Census`), which serves the same bytes over HTTP with the
  service probes bundled into one tar per probe.
- License: CC0 1.0 Universal (public domain dedication), as shipped with the data
- Updates: none, and there never will be - this is a 2012 snapshot

## Tables

| Table | Records | What one row is |
|---|---|---|
| [`census2012_serviceprobes`](census2012_serviceprobes.sql) | 180 B | one Nmap probe of one port: `port`, `proto`, `probe`, `ip`, `time`, `state`, and the banner |
| [`census2012_icmp_ping`](census2012_icmp_ping.sql) | 52 B | one ping: `ip`, `time`, `kind`, `rtt_us`, and the ICMP error if there was one |
| [`census2012_hostprobes`](census2012_hostprobes.sql) | 19.5 B | the census's up/down verdict for an address, with the reason and latency |
| [`census2012_rdns`](census2012_rdns.sql) | 10.5 B | one reverse lookup: the PTR record, or the evdns error code |
| [`census2012_syncscan`](census2012_syncscan.sql) | 2.8 B | one verdict about a set of ports of one address (71 B port results in all) |
| [`census2012_tcpip_fingerprints`](census2012_tcpip_fingerprints.sql) | 80 M | an Nmap OS fingerprint for one address |
| [`census2012_ip_id_sequence`](census2012_ip_id_sequence.sql) | 75 M | how predictable one host's IP ID counter is |
| [`census2012_traceroute`](census2012_traceroute.sql) | 68 M | one traceroute, with the hop addresses pulled out into `hops` |
| [`census2012_files`](census2012_files.sql) | 244,428 | one source file, once its records are in - the coverage map |

Addresses are `IPv4` and times are `DateTime`, rounded to five minutes as the census recorded them.
The five large components are split by /8 block in the source, and the tables are sorted by address,
so a /8 is one range of one table.

## Reading the awkward columns

**Banners are quoted-printable.** A service's response is arbitrary bytes and the census logs are tab
separated text, so `response_qp` holds it escaped: `HTTP/1.1=20200=20OK=0D=0A...`. The `response`
column is an `ALIAS` that decodes it on read, so it costs nothing to store and you can ignore the
encoding entirely:

```sql
SELECT response FROM census2012_serviceprobes WHERE port = 80 LIMIT 1;
```

**Service probe states** are the census's own: `open` (it answered), `open_reset`, `open_timeout`,
`closed_reset`, `timeout`.

**Reverse DNS errors** are libevent's `evdns.h` codes, not DNS RCODEs: 0 none, 1 format, 2
serverfailed, 3 notexist, 4 notimpl, 5 refused, 65 truncated, 66 unknown, 67 timeout, 68 shutdown, 69
cancel, 70 nodata. `name` is empty whenever `error` is not 0. Most of the space has no PTR at all, so
error 3 dominates by an enormous margin.

**Ping results** come in four shapes, which is what `kind` distinguishes: `alive` (with `rtt_us`, and
with `responder` set when the reply came from a different address), `unreachable`, and `icmp_type` /
`icmp_error` for the ICMP messages that came back instead, whose number is in `icmp_code` and whose
text is in `icmp_message`.

**The scanner sometimes spelled it `filterd`.** 111 of the 221 syncscan files carry that instead of
`filtered`; it is read as `filtered`, since it is a typo rather than a state. Any other unexpected
state still fails the load rather than being quietly bucketed.

**A syncscan row is a set of ports**, not one port: the scanner grouped the ports that behaved the
same way. That is how 2.8 billion rows describe 71 billion port results. `arrayJoin(ports)` when you
want one row per port.

## Loading it

```bash
./census2012/populate/run.sh                     # all of it, and then some
CENSUS_COMPONENTS=rdns,icmp_ping CENSUS_JOBS=12 ./census2012/populate/run.sh
CENSUS_COMPONENTS=tcpip_fp CENSUS_BLOCKS=1,2,3 ./census2012/populate/run.sh
```

Decompression is the whole job. ZPAQ 1.10 at the setting the census used squeezes 9.7 TB into 609 GB
and gives it back at about **1.4 MB/s per core** - roughly 80 core-days for the lot, which is why the
census's own code pack ships a script for spreading the work across a LAN. So the loader wants one
worker per core, which is what `CENSUS_JOBS` now defaults to.

It defaulted to 6 for most of this dataset's life, and that was not about decompression at all: the
`plain_rewritable` metadata lock serialised every write to the disk, so extra workers produced
queueing rather than throughput - ten of them once built a 41,000-part backlog that stalled the
writer for hours. With that fixed upstream (ClickHouse#118490 and #123303), measured on a 32-core
machine: **1,225 files/hour at 6 workers, 4,032 at 24, 5,880 at 32**, CPU going from 78% idle to 16%,
and inserts completing immediately throughout. Five times the throughput for a one-word change, once
the thing it was working around was gone. Downloading, by comparison, is nothing: the Internet Archive serves
about 15 MB/s on one stream and 46 MB/s on six, so the 609 GB arrive in a few hours.

The run is resumable at the granularity of one source file. `census2012_files` gets a row when a
file's records are in, and the next run asks the table what is left rather than keeping a state file
that could disagree with it. A file that fails - the archive drops a connection now and then - is
simply not recorded, and the next pass retries it. An insert that dies halfway has still committed
the blocks it got through, so the parts it created are dropped by name and the next pass loads the
file cleanly.

To see how far it has got:

```sql
SELECT component, count() AS files, sum(rows) AS records, formatReadableSize(sum(raw_bytes)) AS raw
FROM census2012_files GROUP BY component ORDER BY records DESC;
```

## Attach

```sql
-- the whole collection (see the top-level README for the disk configuration)
ATTACH DATABASE datasets UUID 'e053c139-f7b8-4c82-acb7-6b259c5b19e8' ENGINE = Atomic
SETTINGS disk = 'datasets', lazy_load_tables = true;
```

or a single table with `./attach.sh table census2012_rdns`.

## Example queries

See [`queries/`](queries/).
