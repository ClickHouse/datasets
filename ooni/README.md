# ooni — internet censorship, measured by volunteers in 200 countries since 2012

Every measurement the [Open Observatory of Network Interference](https://ooni.org) has published:
3.8 billion tests run by OONI Probe users of whether a website, a messaging app, Tor or a VPN can
be reached from their network, with the verdict OONI's pipeline reached on each - anomaly,
confirmed block, or failed measurement. It is the record behind
[OONI Explorer](https://explorer.ooni.org) and most of what is publicly known about who blocks
what, where and since when: Twitter in Russia, WhatsApp in Iran, Wikipedia in Turkey, the
internet shutdowns around elections and protests.

- Measurements: OONI's own export of its `fastpath` table to `s3://ooni-data-eu-fra/clickhouse_export/csv/`
  (anonymous, one zstd CSV per month), and [api.ooni.io](https://api.ooni.io) for the days the
  export does not cover
- Test lists: [github.com/citizenlab/test-lists](https://github.com/citizenlab/test-lists)
- Updates: daily. Probes upload late, so the last few days fill in over the following weeks.

## Licence

**CC BY-NC-SA 4.0** — non-commercial, share-alike, attribution required. That is OONI's licence
for all the data it publishes ([`LICENSE-ooni.md`](LICENSE-ooni.md), full text in
[`CC4.0-BY-NC-SA.md`](CC4.0-BY-NC-SA.md)), and the Citizen Lab test lists are under the same
terms. This collection redistributes the data under those terms; it does not change them. If you
use it, credit the Open Observatory of Network Interference (OONI), and for the test lists the
Citizen Lab.

## Tables

| Table | Rows | Description |
|---|---|---|
| `ooni_fastpath` | 3.8 B | One per measurement: where, which network, which test, of what, and OONI's verdict |
| `ooni_raw_index` | 2.44 B | Where each measurement's raw JSON lives in OONI's bucket, file and line, up to 2025 |
| `ooni_test_lists` | ~40 K | The URLs OONI Probe tests, global and per country, with a category for each |
| `ooni_daily_counts` | ~4,600 | OONI's own count of measurements, anomalies and confirmed blocks per day |
| `ooni_loads` | | The load ledger |

## Reading the measurements

**An anomaly is not a block.** `anomaly` means the measurement looked like interference - a DNS
answer that disagrees with OONI's control, a connection reset, a page much shorter than it should
be. Network trouble, captive portals and geo-blocking by the site itself all produce them. The
practice OONI recommends is to look at the *share* of anomalous measurements for a site on a
network over time, not at single rows; a jump from 2% to 95% is a block. `confirmed` is the strong
signal - the response matched a block page OONI has fingerprinted - and it is never a false
positive, but it misses every block that serves no page.

**Leave out failures.** `msm_failure` is a measurement that did not complete and says nothing
either way. Shares should be taken over `NOT msm_failure`.

**The flags overlap; OONI's counts do not.** A row can be `anomaly` and `confirmed` and even
`msm_failure` at once. OONI Explorer and `ooni_daily_counts` sort each measurement into exactly
one bucket: failure first, then confirmed, then anomaly, otherwise ok. To reproduce their
anomaly count, use `anomaly AND NOT confirmed AND NOT msm_failure`; a plain `countIf(anomaly)`
comes out about 10% higher.

**Two sources, recorded in `source`.** OONI exported its fastpath table up to 2025-05-20 (`'export'`
rows, 2.8 billion); the export has produced only empty files since. Every later day, and the few
earlier days the export ends short of OONI's own count, come from api.ooni.io (`'api'` rows).
Both are the same table on OONI's side and carry the same verdicts and scores, but the API does
not return the probe software, platform, test version, architecture, engine, runtime or test
helper columns. **Those are empty or zero on `'api'` rows**, which is everything from
2025-05-20 on. `test_start_time` on those rows comes from the `report_id` and `domain` from
`domain(input)`, which is how OONI derives them.

**How complete it is.** `ooni_daily_counts` is OONI's own count per day, and the monitor checks
that every settled day holds at least 99% of it. The export's days are typically 0–400
measurements short of today's count, out of 1–2 million: uploads that reached OONI after the
export was taken. A day short by more than 0.5% is fetched from the API instead; the last 30
days are fetched again daily until they stop growing.

**Time.** `measurement_start_time` is the probe's clock, in UTC; a probe with a wrong clock
puts its measurements on the wrong day, occasionally years off.

**Inputs.** For `web_connectivity` the `input` is the URL tested, as it appears in the test lists,
so `ooni_test_lists.url = input` gives its category (queries/04). `domain` is its host.
For `dnscheck` the input is a DNS resolver; most other tests have none.

**Countries and networks** are where the probe was, from its IP address at the time: `probe_cc`
(ISO 3166-1; `ZZ` is unknown) and `probe_asn`. OONI does not publish probe IP addresses.

## The raw measurements are not copied

What OONI calls a raw measurement is the full JSON a probe uploads: every DNS query and answer,
TCP connect, TLS handshake and HTTP request and response body. That is about 27 GB of gzip a day
today and tens of terabytes in all, and it is not copied into this collection. `ooni_raw_index`
says where each one is - an object in OONI's public bucket and a line within it - so ClickHouse
can read it straight from there. **For 2020-10 to 2021-11 the index has no `measurement_uid`**:
OONI recorded those entries by `report_id` and `input` only, so join on that pair for those
months. OONI exported the index along with fastpath, so it
stops at the same point; for later measurements
`https://api.ooni.io/api/v1/raw_measurement?measurement_uid=<uid>` returns the body.

## Loading

`populate` loads the 146 non-empty monthly export files and the 28 index files (three at a time,
each staged in its own table and moved in whole), then every day the export does not cover from
the API, two at a time, 100,000 measurements a page - about a day for the 1 billion
measurements since 2025-05-20. OONI is a small non-profit and the API is what OONI Explorer runs
on, so `OONI_API_JOBS` is kept low on purpose. `update` repeats the cycle daily; the export part
finds nothing to do unless OONI starts exporting again.
