# Open BGP, network-infrastructure and traffic datasets we don't have yet

**Status: all of these were added on 2026-10-16.** See
[`bgp`](../bgp/), [`rir_delegations`](../rir_delegations/), [`rpki`](../rpki/),
[`caida`](../caida/), [`peeringdb`](../peeringdb/), [`ookla`](../ookla/),
[`ip2asn`](../ip2asn/), [`mawi`](../mawi/), [`ripe_atlas`](../ripe_atlas/) and
[`mlab`](../mlab/). Two of the scopes below were narrowed on measurement rather than on
preference, and each dataset's README says exactly how and why: Atlas measurement *results* are
API-only at ~83 KB/s, and MAWI's pcap is tens of terabytes of 96-byte-truncated packets.

M-Lab's raw NDT tests are still not loadable, but no longer for the reason given below. The
BigQuery grant CrUX was waiting on arrived on 2026-10-16 - `roles/bigquery.jobUser` on
`support-services-377714`, see [`bigquery-credentials.md`](bigquery-credentials.md) - and with it
`chrome-ux-report` reads fine while `measurement-lab:ndt.unified_downloads` answers *"User does
not have permission to query table"*. That is M-Lab's grant to make, not ours. Its published
daily statistics are loaded instead.

A survey, probed on 2026-10-15. Every endpoint below was fetched anonymously from this machine;
sizes and row counts are measured, not quoted from documentation. Anything listed as open returned
`200` without credentials.

What the collection already holds nearby: `openintel` (active DNS, 188 B rows), `census2012`
(IPv4 service probes, 182 B rows), `reversedns` (PTR for the routable IPv4 space), `cisco_umbrella` and
`tranco` (domain popularity), `cell_towers` and `mylnikov` (radio geolocation). There is **no
routing data at all** — no BGP, no RPKI, no registry allocations, no interconnection.

## Tier 1 — large, unique, not available as SQL anywhere

### BGP: RouteViews and RIPE RIS

The obvious gap. Both archives are plain anonymous HTTP directory listings of MRT files.

| | RouteViews | RIPE RIS |
|---|---|---|
| root | `https://archive.routeviews.org/<collector>/bgpdata/YYYY.MM/{RIBS,UPDATES}/` | `https://data.ris.ripe.net/rrcNN/YYYY.MM/` |
| collectors | ~30 archiving (`route-views2`, `route-views3/4/6`, `route-views.linx`, `.eqix`, `.amsix`, `.sg`, `.sydney`, `.napafrica`, …) | `rrc00`–`rrc26`, 21 live |
| oldest | `route-views2` 2001.10 (earlier data lives outside `bgpdata/`) | `rrc00` **1999.09** |
| snapshots | RIB every 2 h, 82 MB `.bz2` | `bview` every 8 h, 427 MB `.gz` |
| updates | every 15 min, ~1.5 MB `.bz2` | every 5 min |

Measured on `route-views2`, 2026-09-01:

* `rib.20260901.0000.bz2` — 82 MB compressed, 1.36 GB raw, **1,121,813 IPv4 prefixes** carrying
  **18,942,689 (prefix, peer) entries**.
* `updates.20260901.0000.bz2` — 1.5 MB compressed, 89,367 MRT records, **243,994 announcements**
  and **12,748 withdrawals**, i.e. ~257 k rows per 15 minutes per collector, ~24.6 M rows/day.

So the scope decision dominates the design:

* all collectors × all updates ≈ **1.5 B rows/day**, and the archive is 27 years deep;
* one RIB snapshot per collector per day ≈ 19 M rows × 30 collectors = **570 M rows/day**.

A sane first cut is two tables — `bgp_updates` (announce/withdraw events) and `bgp_ribs` (one
snapshot per collector per day) — over a chosen collector subset, with the full set as a later
backfill, the way `openintel` was staged.

**ClickHouse cannot read MRT.** The loader has to decode. Options: `bgpdump` (C, fast),
`bgpreader`/libBGPStream (C, knows both archives natively and handles the directory layout), or a
small parser of our own — the ~40-line one used for the measurements above is at
`/home/ubuntu/.claude/jobs/*/tmp/mrtcount.py` and handles `BGP4MP_ET/MESSAGE_AS4` plus
`TABLE_DUMP_V2`. `bgpreader` is probably right: it already does collector discovery, resumption
and RIB+update interleaving, which is most of the loader.

### RIR delegation history

`delegated-<rir>-extended-YYYYMMDD` from all five registries, daily, anonymous:

| RIR | archive |
|---|---|
| APNIC | `https://ftp.apnic.net/stats/apnic/` — year dirs 2001→2026 |
| RIPE NCC | `https://ftp.ripe.net/pub/stats/ripencc/` — 2003→2026 |
| AFRINIC | `https://ftp.afrinic.net/pub/stats/afrinic/` — 2005→2026 |
| ARIN | `https://ftp.arin.net/pub/stats/arin/` — flat, ~3 years retained + a 2017 dir |
| LACNIC | `https://ftp.lacnic.net/pub/stats/lacnic/` — flat, recent only |

One RIPE NCC daily file is **260,844 records**. Five RIRs × ~8,000 days ≈ **5 B rows**. This is
the authoritative record of which prefix and which ASN was allocated to which country on which
date, and the day-by-day history is not queryable anywhere. ARIN and LACNIC prune, so the deep
history for those two would have to come from a mirror or be accumulated going forward.

### RPKI

`https://ftp.ripe.net/rpki/<tal>/YYYY/MM/DD/` — 12 TALs (`ripencc`, `arin`, `apnic`, `afrinic`,
`lacnic`, plus the historical split `apnic-*` ones), daily since **2011**, each day holding
`roas.csv.xz`, `output.json.xz` and the whole `repo.tar.xz`. One day of `ripencc.tal` is
**360,227 ROA rows** (`URI, ASN, IP Prefix, Max Length, Not Before, Not After`). Full history
across TALs ≈ **1–2 B rows**. Joins directly against the BGP tables: "when did this prefix become
RPKI-valid", "which announcements were invalid at the time they were made".

### M-Lab

Public GCS bucket `archive-measurement-lab`, anonymous, with `ndt/` back to 2009 plus `ooni/`,
`wehe/`, `neubot/`, `paris-traceroute/`, `traceroute/`, `sidestream/`, `msak/`, `utilization/`.
Billions of throughput and latency measurements with client geolocation and ASN.

The raw layout is hostile: millions of small `.tgz`, e.g.
`ndt/ndt7/2026/09/01/20260901T000041.921688Z-ndt7-mlab3-nuq04-ndt.tgz` at 6–63 KB each. Loading
those one by one is not viable. The practical path is the one already built for CrUX — `bq extract`
from the `measurement-lab` BigQuery public dataset to Parquet, then `s3`/`gcs` into ClickHouse.
(Not the `bigquery()` table function; see
[bigquery-table-function-throughput.md](bigquery-table-function-throughput.md).)

## Tier 2 — small, cheap, and they make Tier 1 useful

* **CAIDA AS relationships** — `https://publicdata.caida.org/datasets/as-relationships/`,
  `serial-1` monthly from **1998-01**, `serial-2` current. 2026-10-01 has **657,444 links**;
  ~340 months ≈ 150 M rows. Open, no login.
* **CAIDA prefix2as** — `datasets/routing/routeviews-prefix2as/`, daily since 2005, v4 and v6.
* **CAIDA AS organizations, IXPs, cloud prefixes, geofeed-whois** — all under `publicdata`, open.
* **PeeringDB** — live API is small and fully open: 35,647 networks, 5,884 facilities, 1,329 IXPs,
  66,430 network-at-IX records, 35,077 orgs. More interesting, **CAIDA mirrors daily PeeringDB
  snapshots for 2016→2026** (`datasets/peeringdb-v2/`), which turns it into a decade-long time
  series of global interconnection.
* **bgp.tools `table.jsonl`** — 76.7 MB, the current global prefix→ASN table. Requires a
  descriptive `User-Agent`; the default one gets `403`. Snapshot only, so history must be
  accumulated.
* **iptoasn.com** (`ip2asn-v4.tsv.gz`, 7 MB, public domain) and **DB-IP lite** (CC BY) if a
  standing IP→ASN/country join table is wanted.

## Tier 3 — real traffic, heavier or encumbered

* **MAWI / WIDE transit traces** — `https://mawi.wide.ad.jp/mawi/samplepoint-{A..G}/`, one
  anonymized 15-minute pcap per day. `samplepoint-F/2026/202601011400.pcap.gz` is **3.73 GB**
  gzipped. The whole F series is tens of TB and per-packet rows would run to hundreds of billions,
  so a flow-level or sampled table is the realistic shape. Free for research; cite the USENIX 2000
  FREENIX paper.
* **Ookla Speedtest open data** — `s3://ookla-open-data`, anonymous, clean Parquet that ClickHouse
  reads directly with `NOSIGN`. 64 files, **15.7 GB**, 2019Q1→2026Q3, fixed and mobile, quarterly
  tiles. 2025Q1 fixed alone is **6,364,159 rows**. Trivially loadable — *but the license is
  CC BY-NC-SA 4.0*, non-commercial, which is a question for this collection rather than a
  technical one.
* **RIPE Atlas** — worth knowing the bulk story is weaker than it looks.
  `ftp.ripe.net/ripe/atlas/measurements/` (daily `meta-YYYYMMDD.txt.bz2`, 2015→now) is
  **metadata only**, and `data-store.ripe.net/datasets/atlas-daily-dumps/` is probe
  connect/disconnect events with roughly a 30-day retention. Actual ping/traceroute/DNS results
  come from the REST API per measurement — a large harvest, but the same shape as the arXiv OAI
  loader, and the built-in measurements alone (all probes against the root servers, continuously)
  would be a strong dataset.

## Probed and not open

* **CAIDA Ark traceroute, UCSD Network Telescope, DDoS and passive backbone traces** —
  `datasets/topology/ark/ipv4/probe-data/` contains only `README.txt` and the AUA PDF. Signed
  agreement required.
* **Packet Clearing House raw routing data** — `302` to `/user/login`.
* **Cloudflare Radar** — API only, auth required, rate limited, no bulk export.
* **DNS-OARC DITL** — membership/agreement.
* **IODA** — aggregates via API only.
* **Rapid7 Project Sonar / scans.io** — effectively retired.
* **IYP (Internet Yellow Pages)** — listings were flaky when probed, and it is derived from
  sources already listed above, so low marginal value.
* **MerkleMap DNS records database** — technically ideal and license-blocked. One
  `merklemap_dns_records_database_25_10_2024.jsonl.xz`, **41.0 GiB compressed, 417.6 GiB
  uncompressed** in 17,818 xz blocks (so it parallel-decompresses), measured 2026-11-20 from a
  copy on an internal host. JSON Lines, one object per hostname, each carrying a `results` array
  of per-record-type answers — `A`, `AAAA`, `CAA`, `MX`, `NS`, `SOA`, `TXT`, `HTTPS`, `NAPTR`,
  `PTR`, `SVCB`, `TLSA` — with a `query_timestamp` on every one and an `error` object where the
  lookup failed. Scanned 2024-10-22, over 700 million hostnames and more than 4 billion records,
  the hostnames taken from certificate transparency logs. It would have been a strong companion
  to `openintel` and `reversedns`: forward records, far wider in type coverage than either.

  **It is licensed CC BY-NC-SA 4.0**, and the vendor sells commercial use separately ("Request
  commercial use" on the same page). The live page now 404s; the license line is in the
  2024-11-10 Wayback capture of `merklemap.com/dns-records-database`. Non-commercial rules it out
  of this collection on the same grounds as GADM, and the ShareAlike term would reach further
  than the dataset itself. Dropped 2026-11-20 without loading.

  **Added 2026-11-27 as [`merklemap`](../merklemap/)**, after the collection's policy changed:
  non-commercial data may be catalogued and redistributed under its own terms, with the license
  shipped beside it (as `ooni` and `criteo` are). The download now needs a MerkleMap sign-in, so
  the loader reads the copy mirrored to `raw/merklemap/`.

## Recommendation

BGP first, and it is not close: RouteViews + RIS is the largest open dataset in this space, it has
a 27-year history, it is the one people repeatedly want to query in SQL and cannot, and the three
Tier-2 CAIDA/PeeringDB tables plus RPKI turn it from a pile of prefixes into something you can ask
real questions of. The open question before starting is scope — which collectors, and whether
updates go in at full fidelity from the beginning or only snapshots do.
