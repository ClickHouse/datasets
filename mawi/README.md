# MAWI — twenty-seven years of the same measurement on one Japanese backbone link

Twenty-seven years of the same measurement on the same transit link: what the traffic on a
Japanese academic backbone was actually made of, every day since 1999.

- Source: the [MAWI Working Group traffic archive](https://mawi.wide.ad.jp/mawi/), WIDE Project
- Coverage: 1999 → today, seven sample points, ~50,000 traces
- Updates: daily
- License: free for research use. Cite WIDE's USENIX 2000 FREENIX paper, *"An Internet Traffic
  Data Repository: The Architecture and the Design Policy"*. The captures are anonymized.

## Tables

| Table | Description |
|---|---|
| `mawi_traces` | one capture: when, how long, how many packets, how fast |
| `mawi_protocols` | what the traffic was made of, as a tree |
| `mawi_packet_sizes` | the packet size histogram, where the analysis page carried one |
| `mawi_files` | the load ledger |

## The longest continuous record of what internet traffic is made of

WIDE has captured a transit link and published the capture every day since 1999 — an hour at a
time in the early years, fifteen minutes a day from 2006. Because it is the *same link, measured
the same way, for twenty-seven years*, the protocol breakdown is the clearest public record there
is of how traffic composition changed: the rise of HTTP, its replacement by HTTPS, the collapse of
SMTP and FTP, and the arrival of QUIC showing up as `https` underneath `udp`.

Reading down `mawi_traces` is the same story in one column: 2.64 Mbps and 3.6 million packets an
hour in May 1999; **811 Mbps and 151 million packets in fifteen minutes** in January 2026.

```sql
SELECT toStartOfYear(t.start_time) AS year,
       round(100 * sum(p.bytes) / sum(tot.bytes), 2) AS pct_of_bytes
FROM datasets.mawi_protocols AS p
INNER JOIN datasets.mawi_traces AS t ON p.samplepoint = t.samplepoint AND p.trace_id = t.trace_id
INNER JOIN (SELECT samplepoint, trace_id, bytes FROM datasets.mawi_protocols WHERE protocol = 'total') AS tot
  ON p.samplepoint = tot.samplepoint AND p.trace_id = tot.trace_id
WHERE p.protocol = 'https'
GROUP BY year ORDER BY year;
```

## The protocol tree, and the trap in it

`mawi_protocols` is an indented report flattened into rows. `depth` is the indentation: `total`
and `ip` at 1, `tcp`/`udp`/`icmp` at 2, `http`/`https`/`dns` at 3.

**The names repeat across branches.** `dns` and `https` each appear under `tcp` *and* `udp`, and
again under `tcp6` and `udp6` — four rows per name, all at depth 3. That is why `parent` exists.
Without it those ten rows collapse into four and every per-protocol total is quietly wrong; the
monitor asserts `(protocol, parent, depth)` stays unique per trace so it cannot regress.

The rows at each depth sum to their parent, so **summing a trace without filtering on depth counts
the same bytes several times over.**

## What is not here: the packets

The captures themselves are not loaded. One daily trace is 3.7 GB gzipped and 151 million packets;
the `samplepoint-F` series alone is tens of terabytes, decoding all of it would be months of CPU,
and the result would be a trillion rows truncated at 96 bytes per packet anyway — MAWI captures
headers, not payloads (`cap_len` says exactly how many bytes survived).

The archive is public and every row of `mawi_traces` names its file, so pulling one is direct:

```sh
curl -O https://mawi.wide.ad.jp/mawi/samplepoint-F/2026/202601011400.pcap.gz
```

## Why some columns are null on the recent traces

`flows`, `avg_packets_per_flow` and the address counts come from the analysis page, and WIDE moved
those figures onto separate linked pages in the later years. A null means *this page did not
report it*, not *there were no flows*. The older, hourly traces carry all of it inline.

## Example queries

See [`queries/`](queries/).
