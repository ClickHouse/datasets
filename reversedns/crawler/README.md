# doh_crawler — an asynchronous DNS-over-HTTPS crawler

A prototype replacement for the shell pipeline that produced the 2023 reverse DNS scan, aimed at a
new, recurring dataset: the whole routable IPv4 reverse DNS space roughly once a week, plus forward
DNS for a list of names, so that changes in DNS resolution can be observed over time.
**Prototype, not wired into any loader yet.**

The 2023 scan (`queries.txt` in ClickHouse/reversedns.space) was `xargs -P1000` over the /24s, each
one a `bash` running one `curl` with 256 `--next` requests to Cloudflare's JSON API, and a
`clickhouse-client` per /24 to insert the result. It took ten days for 3.69 billion queries, about
4,300 per second. This is a single Rust binary — tokio, reqwest over HTTP/2 with rustls, and
hickory-proto for the DNS messages — that keeps thousands of queries in flight over a few dozen
multiplexed HTTP/2 connections, in RFC 8484 wire format rather than JSON.

## Build and test

```sh
curl -sSf https://sh.rustup.rs | sh -s -- -y --profile minimal   # if there is no cargo
cargo build --release                                            # target/release/doh_crawler
./test.sh                                                        # unit tests + live checks, ~10 s
```

`test.sh` asks the live resolver questions with known answers (1.0.0.1 is `one.one.one.one`,
example.com has a null MX, a made-up name is NXDOMAIN), checks that shards add up, and loads the
output into [`schema.sql`](schema.sql) with clickhouse-local.

## Usage

```sh
# Reverse DNS: shard 17 of a 256-unit scan of all routable IPv4, compressed on the way out.
doh_crawler ptr --shard 17/256 --concurrency 8000 --connections 64 | zstd > ptr-017.json.zst

# Only some networks, in address order.
doh_crawler ptr --cidr 1.1.1.0/24,8.8.8.0/24 --sequential

# Forward DNS for a list of names.
doh_crawler forward --input domains.txt --types A,AAAA,NS,MX,TXT,CAA -o out.json
```

Common options: `--resolver` (`cloudflare`, `cloudflare-ip`, `google`, `quad9` or `label=url`,
repeatable — queries are spread round-robin and each row records who answered), `--connections`
per resolver, `--concurrency` (queries in flight), `--qps` (a global ceiling, retries included),
`--timeout`, `--retries` (transport errors), `--servfail-retries`, `--dnssec-ok`, `--authority`
(keep the authority section too), `--stats-interval`, `--max-error-rate`.

### How the address space is visited

The default set is 0.0.0.0/0 minus the special-purpose blocks (private, loopback, link-local, CGNAT,
documentation, benchmarking, multicast, 240/4): **3,702,258,688 addresses** in 12 ranges. They are
visited in a keyed pseudo-random order — a 4-round Feistel network over the index, cycle-walked into
range — so consecutive queries hit unrelated networks. The old pipeline sent all 256 queries of a
/24 at once, i.e. bursts at one authoritative server; here a /24's 256 addresses are spread over the
whole run.

`--shard K/N` takes the K-th contiguous slice of that permuted order. For a fixed `--seed` and address
set the shards are disjoint and cover the set exactly, so a full scan is N independent units that
can be retried individually, which is how the repository's loaders like to work.

### Output

One JSON line (JSONEachRow) per query, including queries that never got an answer — those have
`status` 65535 and an `error` — so a unit's output is complete exactly when it has as many lines as
the shard has addresses. The crawler checks this itself and exits non-zero if not.

```json
{"ad":false,"answers":[{"data":"one.one.one.one","name":"1.0.0.1.in-addr.arpa","ttl":1800,"type":"PTR"}],
 "attempts":1,"cd":false,"ede":[],"ip":"1.0.0.1","name":"1.0.0.1.in-addr.arpa","ra":true,"rd":true,
 "resolver":"cloudflare","rtt_ms":54.3,"status":0,"tc":false,"time":"2026-12-04 18:09:25.286","type":"PTR"}
```

- `answers` is the whole answer section in presentation format, trailing dots dropped as in the 2023
  table. RFC 2317 classless delegations show up as a CNAME (`252.248/29.247.177.12.in-addr.arpa`),
  sometimes followed by the PTR.
- `ede` is Extended DNS Errors (RFC 8914). This is new information the 2023 scan did not have:
  Cloudflare says *why* a SERVFAIL happened (22 no reachable authority, 23 network error,
  14 zone not loaded, 20 not authoritative), and also flags answers where an upstream refused it
  (18 prohibited).
- The query sets the AD bit (RFC 6840), so `ad` says whether the resolver validated the answer, as
  the JSON API did in 2023.
- TXT strings of one record are concatenated (hickory's presentation), which is how SPF/DKIM
  consumers read them anyway.

### Failure handling

- Transport errors, timeouts and non-200 responses are retried (`--retries`, default 4) with
  exponential backoff, on the next connection; 429 and 5xx back off longer.
- A SERVFAIL is retried once (`--servfail-retries`) since at a recursive resolver it is often an
  upstream timeout; the last answer is the one recorded, with `attempts`.
- The crawler aborts with exit status 3 if a whole stats interval has more than half of its queries
  failing at the transport level (a resolver that has started refusing), and exits 3 at the end if
  failures overall are above `--max-error-rate` (1%). A refusing source must not turn into a
  silently partial dataset.

## Measurements (2026-12-04, this machine, Cloudflare)

| Run | Queries | Settings | Rate | Failed | Notes |
|---|---|---|---|---|---|
| PTR, random sample | 100,000 | 2,000 in flight, 16 conns | 3,300/s | 0 | 32% of one core, 150 MB |
| PTR, random sample | 300,000 | 8,000 in flight, 64 conns | 13,000/s | 0 | rate scales with in-flight: latency-bound |
| PTR, one full unit (`--shard 2/256`) | 14,461,948 | 8,000 in flight, 64 conns | **13,783/s** sustained, 17 min 29 s | 0 | 1.46 cores, 500 MB RSS, 515 MB of zstd JSON |
| Forward, Tranco top 100k × A,AAAA,NS,MX | 400,000 | 4,000 in flight, 32 conns | 12,500/s | 0 | 99.4% NOERROR, median 30-37 ms |

Random PTR lookups mostly miss the resolver's cache, so a query takes ~0.6 s on average and the
rate is in-flight / latency; no 429 or other HTTP error was seen at 14k/s. At that rate a full scan
of 3.70 billion addresses is **~75 hours**, against ten days for the shell pipeline. The full unit
answered NOERROR 34.6%, NXDOMAIN 58.1%, SERVFAIL 7.4% (after one retry); the 2023 scan had 35%
NOERROR.

The unit compared with the 2023 `reversedns` table, address by address:

| | addresses | |
|---|---|---|
| no name either time | 8,945,507 | 61.86% |
| same name | 3,886,670 | 26.88% |
| name changed | 604,800 | 4.18% |
| name lost since 2023 | 554,256 | 3.83% |
| new name since 2023 | 470,715 | 3.25% |

About 11% of the space changed in three years — the signal a weekly scan would resolve in time.
("Lost" includes this run's SERVFAILs, so part of it is resolution failure rather than removal.)

HTTP/2 connections are long-lived and multiplexed, not pipelined: each `--connections` slot is one
TLS connection (64 established during the unit), queries are dealt to them round-robin, so each
carried ~125 concurrent streams and ~225,000 queries over the run; answers come back in any order.

## What a dataset would need next

- A loader in the repository's style: `populate`/`update` iterating the 256 shards of a scan into
  staging (the ledger after the insert, not before), `scan` set to the date the scan started.
- A decision on what is kept: the draft [`schema.sql`](schema.sql) keeps NXDOMAIN rows, unlike the
  2023 table, because a name disappearing is half of what a recurring scan observes.
- Etiquette: a full scan is ~3.7 billion queries to one public resolver per week. At 13–14k/s it is
  three days; `--qps` makes it a week at ~6,100/s if that is the politer choice. Spreading over
  Cloudflare + Google + Quad9 is supported, but answers from different resolvers are not strictly
  comparable (different caches, different EDE vocabularies), so one resolver per scan is cleaner.
- The forward input list (Tranco, the Common Crawl index hosts, CT log names from merklemap, zone
  files) is a separate decision; the crawler takes any list.
