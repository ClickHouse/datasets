# minicrawl-crawler (prototype, not in use)

A replacement for the crawl that feeds this dataset. The crawl runs on the Cloud service in
`MARKETING_CH_*`: for each of the Tranco top million it runs

```
curl -v -s -S --compressed --max-redirs 10 --max-time 10 -H 'User-Agent: ...' -L http://<domain>
```

as a process of its own, 100 at a time under GNU `parallel`, and inserts `(date, rank, domain, log,
content)` into `default.minicrawl`. The materialized view `views.minicrawl_processor` parses those
rows into `default.minicrawl_processed`, which is what [`../populate`](../populate) copies here.

This program does the same with libcurl's multi interface. Each worker thread drives hundreds of
transfers from one event loop, DNS runs on libcurl's resolver threads, the CA store is parsed once per
thread instead of once per site, and nothing goes through the disk. It writes the raw table's rows as
RowBinary:

```
./build.sh
./minicrawl-crawler --threads 8 --parallel 500 --rate 200 --progress < domains.tsv |
    clickhouse-client --query "INSERT INTO default.minicrawl FORMAT RowBinary"
```

`domains.tsv` is `rank<TAB>domain`, one site per line. The live crawl is unchanged: this has been
built and tested here only.

## The log is the curl tool's

The view takes most of its 120 columns out of `log` with regular expressions, so the transcript is
rebuilt as `curl -v` prints it. It uses the same debug callback as the tool (`src/tool_cb_dbg.c`), with
the `* `, `< `, `> `, `{ `, `} ` prefixes, the collapsed `[N bytes data]` lines, and the
`curl: (N) message` line the tool adds on a failure. There is one deliberate difference. Transfers of a
thread share a connection cache, and when it is full, libcurl reports closing the oldest connection
into whichever transfer is adding one. Those two lines are dropped, because a process per site never
printed them.

`test.sh` checks this: it fetches sites with both the crawler and `curl -v` (same libcurl) and compares
the transcripts after masking digits, header values and address order. On two samples of 40 sites
spread over the ranking, 35 and 36 were identical. Every other one differed only in what its server
sent on the second fetch (an `Age` or `cf-cache-status` header, where a chunk of the body ended).

## What changes with libcurl 8

The crawl has run with curl 7.81 and OpenSSL 3.0. With libcurl 8.18 and OpenSSL 3.5:

- The handshake offers the hybrid post-quantum group X25519MLKEM768 by default.
- The log names the negotiated group: `SSL connection using TLSv1.3 / TLS_AES_256_GCM_SHA384 / X25519MLKEM768 / id-ecPublicKey`.
  Under 7.81 that line stopped after the cipher, so no crawl so far records the group. A server could
  not have chosen ML-KEM anyway, because the crawler never offered it.
- Several lines the view parses are phrased differently: `ALPN: server accepted h2` (was `ALPN,
  server accepted to use h2`), the certificate block is indented by three spaces (was two), and
  `SSL certificate verified via OpenSSL.` (was `SSL certificate verify ok.`).
- IPv6 is tried first, and on a host without an IPv6 route the log starts with a failed
  `Trying [2606:...]:80` before the IPv4 attempt.

The view as it is would return nothing for `alpn_protocol`, `certificate_ok`, `certificate_cn` and
the two certificate dates of every new row. [`processor.sql`](processor.sql) is its SELECT changed to
read both formats:

| Column | Change |
|---|---|
| `alpn_protocol` | either ALPN phrasing |
| `certificate_ok` | either verification line |
| `certificate_cn`, `certificate_start_date`, `certificate_expire_date` | two- or three-space indent |
| `resolved_address`, `final_resolved_address` | the address connected to, from `Connected to` / `Established connection to`, not the first one tried |
| `tls_group` | new: the third field of the `SSL connection using` line |

Deploying it needs a `tls_group` column in `default.minicrawl_processed` and in our `datasets.minicrawl`
first. `tls_cipher` is left as it is: it keeps only the first word of a TLS 1.2 suite (`\w+` stops at
`-`), which the TLS key exchange queries rely on.

The parser was tested on 2,000 sites (every 500th of the 2026-12-03 Tranco list):

- Run over curl 7.81 rows of the same sites from 2026-11-21, it gives the original view's output in
  every column of 118 rows, except the resolved address of 1 row and the final address of 5. Those
  are sites whose first address failed: for `dot.pub` the original records 120.53.53.53, which was
  tried, and the new one 1.12.12.12, which answered.
- Over the crawler's rows, the five columns are filled again (68.5-69.8% of sites, against
  63.6-66.9% in the old crawl of the same sites).
- Of the 1,396 TLS handshakes, 978 negotiated X25519MLKEM768, 355 X25519, and the rest NIST curves
  (secp256r1/384r1/521r1) or ffdhe3072.

## Speed, and what limits it

5,000 sites, on this machine (32 cores, Ubuntu 26.04, AWS):

| Run | Wall | CPU (user + sys) | Failed |
|---|---|---|---|
| `curl` processes, 100 at a time | 69 s | 90 s | 865 |
| crawler, 1 thread × 100 | 73 s | 53 s | 871 |
| crawler, 8 × 500, `--rate 100` | 62 s | 56 s | 898 |
| crawler, 8 × 500, `--rate 200` | 37 s | 53 s | 868 |
| crawler, 8 × 500, `--rate 400` | 24 s | 43 s | 1,457 |
| crawler, 8 × 500, no rate limit | 22 s | 22 s | 3,769 |

The rate-limited runs used a fresh sample each, so the DNS cache did not help them.

At the same 100 in flight, the crawler takes about as long as the processes, because a site takes
about 1.4 s, mostly waiting. It uses 41% less CPU. Beyond that the limit is DNS, not transfers. The
machine resolves through the VPC resolver, which answers about 1,024 queries a second per interface,
and a site costs two to four. Unthrottled, 3,339 of the failures were `Resolving timed out`. Hence
`--rate`, which caps new sites a second across all threads, separately from the transfers in flight.
At 200 a second the failure rate is the old crawl's (17%), the run is 1.9 times faster, and the top
million would take about 85 minutes against about 3.8 hours. Memory peaked at 2.2 GB with 4,000
transfers in flight.

Going faster needs a resolver of the crawler's own, for example a local caching recursive resolver
(unbound) that queries authoritative servers directly instead of the VPC resolver. Nothing in the
program would change.

## Options

```
--date YYYY-MM-DD        date column (default: today, UTC)
--threads N              event loops (default 8)
--parallel N             transfers in flight per thread (default 200)
--rate N                 new sites a second, all threads together (default 0: no limit)
--timeout-ms N           total time per site, redirects included (default 10000, as --max-time 10)
--connect-timeout-ms N   (default: libcurl's)
--max-redirs N           (default 10)
--max-body-bytes N       abort a larger body with curl error 63 (default 0: no limit, as now)
--ipv4 | --ipv6          one address family only (default: both)
--user-agent STRING      (default: the Firefox 84 string the crawl has always sent)
--progress               a progress line on stderr every 10 s
```

The crawl has never capped the body. Ten sites serve front pages of 0.76-2.4 GB, and copying those
here took most of the work in [`../lib.sh`](../lib.sh) (`cloud_copy_into`). `--max-body-bytes` would
end that at the source, as a decision for whoever runs the crawl.
