# Open amateur radio datasets we don't have yet

**Status: the three recommended in *What I would build* were added on 2026-10-16** — see
[`wspr`](../wspr/) (11,355,243,459 rows), [`rbn`](../rbn/) (2,329,849,024) and
[`fcc_amateur`](../fcc_amateur/) (1,697,931 licenses and 5,168,198 history rows). All three
backfilled completely and all three monitors pass. The FCC tables carry no
names and no street addresses; that decision and the checks enforcing it are in
[`fcc_amateur/README.md`](../fcc_amateur/README.md). The contest logs are still a candidate.

A survey, probed on 2026-10-16. Every endpoint below was fetched anonymously from this machine;
sizes, row counts and schemas are measured, not quoted from documentation. Anything listed as open
returned `200` without credentials.

What the collection already holds nearby: `celestrak` (orbital elements for everything in orbit,
including the amateur satellites), `adsb` and `ais` (the other two hobbyist-receiver networks),
`cell_towers` and `mylnikov` (radio geolocation), `ndbc_buoys` and `environmental_sensors`. There
is **no amateur radio data at all** — no propagation reports, no callsign registries, no contest
logs.

The headline: **WSPR is a 12.3-billion-row propagation dataset in 219 anonymous files**, it is the
largest open record of HF radio propagation that exists, and nobody serves it as SQL except one
volunteer-run instance that forbids commercial use.

## Tier 1 — large, unique, not available as SQL anywhere

### WSPR spots — `https://www.wsprnet.org/archive/`

The Weak Signal Propagation Reporter network: low-power beacons transmit a callsign, grid square
and power level, and every receiver that decodes one reports it. One row is *one radio path
measured at one instant*, with both ends located and the signal-to-noise ratio recorded. There is
no other dataset of this shape at this scale.

A plain Apache directory listing. Monthly `wsprspots-YYYY-MM.csv.gz`, no credentials, no user
agent needed:

| | |
|---|---|
| files | 219 `.csv.gz` (plus `.zip` duplicates of each — take the gz) |
| coverage | `2008-03` → `2026-05` |
| compressed | **195.3 GB** |
| rows | **11,355,243,459** as loaded. The last id in `2026-05` is 12,309,645,039 and the ids are sequential, so roughly 950 million of them were never published or were withdrawn. |
| download rate | 143 MB in **1.3 s** measured, ~113 MB/s — the whole archive is ~30 min of wire time |

Headerless CSV, 15 columns, and **the schema has not changed since 2008** (verified on 2008-03,
2012-06, 2015-06, 2019-06, 2023-06, 2026-04, 2026-05 — all 15 columns, same order):

```
spot_id, timestamp(unix), reporter, reporter_grid, snr_db, frequency_mhz,
tx_call, tx_grid, power_dbm, drift_hz, distance_km, azimuth, band_mhz, version, code

295650806,1433116800,AJ8S,EM89bt,-20,10.140227,DF5FF,JO40kd,37,0,6905,300,10,2.0_r1714,0
```

Measured: `wsprspots-2015-06.csv.gz` is 143,125,600 bytes and **7,668,484 rows**. Recent months
are 3+ GB compressed each (`2025-03` is 3.5 GB, the largest).

**Two things to know before building this.**

*The archive has stalled.* The newest file is `wsprspots-2026-05.csv.gz`, 14 MB, last modified
**2026-05-24** — five months ago. `2026-06` through `2026-10` are 404. The data itself did not
stop: spots are still arriving (see below). Whatever generates the monthly files broke in May and
nobody has restarted it. A loader built on this archive alone would be five months stale on the
day it shipped, and the gap is ~950 M rows.

*There is a live ClickHouse instance already, and we cannot use it.* `db1.wspr.live` serves the
same data over the ClickHouse HTTP interface, anonymously, to **12,835,250,726 rows current to the
minute** — I queried it. Its schema (`wspr.rx`, 20 columns) is better than the CSV: it carries
`rx_lat`/`rx_lon`/`tx_lat`/`tx_lon` already resolved from the grid squares. Rows per year, from
that instance:

| 2008 | 2012 | 2016 | 2020 | 2023 | 2025 | 2026 |
|---|---|---|---|---|---|---|
| 2.8 M | 36 M | 191 M | 786 M | 1.66 B | 2.32 B | 1.97 B so far |

But wspr.live states: *"You are allowed to use the services provided on wspr.live for your own
research and projects, as long as the results are accessible free of charge for everyone. You are
**not allowed to use this service for any commercial or profit oriented use cases**."* That is a
restriction on their service, not on WSPRnet's data — but we are a commercial entity, so the
archive files are the correct source and wspr.live is at most a cross-check.

*And WSPRnet publishes no license we can read.* The archive directory is served openly, but
`wsprnet.org/drupal/` returns 403 to an anonymous fetch and the terms pages are behind a login.
The data is volunteer-contributed and has been republished by third parties for years (wspr.live,
wspr.rocks, several map sites, all linked from WSPRnet's own front page), but **"everyone does it"
is not a license**. This one needs an email to WSPRnet before it ships, not after.

Sort key would be the point of the design: `(band_mhz, tx_call, timestamp)` answers "how did this
station propagate over the cycle", `(timestamp, band_mhz)` answers "what was the band doing at
0400Z on the day of the flare". Probably both, via a projection.

### Reverse Beacon Network — `https://data.reversebeacon.net/rbn_history/`

The same idea as WSPR but for real operators rather than beacons: automated CW, RTTY and PSK
skimmers listen across each band and report every callsign they decode calling CQ. (Not FT8 — the
modes actually present in a recent day are CW, RTTY, PSK31, PSK63 and FM. PSK Reporter is where the
FT8 traffic goes, and it is in Tier 3.) Where WSPR measures a
designed beacon path, RBN measures *actual operating* — which is why contest weekends are visible
in it as step changes.

Daily `YYYYMMDD.zip`, each containing one CSV **with a header**:

| | |
|---|---|
| coverage | **2009-02-21** → yesterday (2026-10-15 fetched fine) — binary-searched, 02-20 is 404 |
| layouts | **two**: 11 fields and no header until 2010-12-31, 13 with a header from 2011-01-01 |
| compressed | **~22 GB** estimated from 3 sampled days per year × 18 years |
| rows | **2,329,849,024** as loaded; the estimate below was from 526,744 rows in a 5.34 MB zip (2024-01-15) and came out low |
| columns | 13: `callsign, de_pfx, de_cont, freq, band, dx, dx_pfx, dx_cont, mode, db, date, speed, tx_mode` |

```
ND7K,K,NA,7035.3,40m,N4KS,K,NA,CQ,24,2024-01-15 00:00:00,20,CW
```

One wrinkle, and it is the kind that costs an afternoon: **the directory listing returns 403, the
files return 200**, and only with a browser `User-Agent` — the default curl agent gets 403 on both.
So there is no listing to enumerate; the loader generates dates from 2009-02-21 forward and
tolerates 404s, exactly the way `rir_delegations` does.

RBN is current where WSPR's archive is stale, it covers 2009 onward, and it is a fifth of the size.
If only one of these two gets built first, it should probably be this one.

### Contest logs — CQ WW and ARRL

Every QSO of every entrant, in Cabrillo, published deliberately. CQ's policy page says it plainly:
*"It is our policy to make the logs of all entries (except checklogs) public… All logs have had the
ADDRESS and EMAIL fields removed."* **Already PII-scrubbed at the source**, which is unusual and
worth noticing.

A QSO line is a complete contact record — both callsigns, frequency, mode, UTC minute, both
exchanges:

```
QSO:    7028 CW 2023-11-25 0639 Z32TO 599 15    4Z5LA 599 20    0
```

| | CQ WW | ARRL |
|---|---|---|
| index | `https://www.cqww.com/publiclogs/<year><cw\|ph>/` | `https://contests.arrl.org/publiclogs.php?eid=<n>&iid=<n>` |
| log | `…/<callsign>.log` (lowercase) | `…/showpubliclog.php?cn=<contest>&yr=<year>&call=<call>` |
| oldest | **2005** (2000 is 404) | varies per contest |
| contests | WW, WPX, WW RTTY, WPX RTTY, 160, VHF, WW DIGI | **21**, from 10 GHz to Sweepstakes |
| measured | 2023 CW: **7,611 logs**; 2025 SSB: 10,197 | IARU HF 2025: **4,812 logs** |

Logs per CQ WW year-mode, measured: 3,863 (2005 CW) → 7,165 (2015 CW) → 10,197 (2025 SSB). Mean
QSOs per log on a 12-log random sample of 2023 CW: **442** (median far lower — the distribution is
very long-tailed, from 26 to 1,731 in that sample). So CQ WW 2023 CW alone is ~3.4 M QSOs, CQ WW
across both modes and 21 years is of order 100 M, and all of CQ plus all of ARRL is plausibly
**several hundred million QSOs**.

Two properties make this more interesting than its size suggests:

* **Every QSO appears twice** when both operators submit — once from each side, with independently
  logged times and exchanges. That is a self-checking dataset, and it is exactly what the contest
  committees' log-checking software exploits. "How often do two humans disagree about what just
  happened on the air" is a question almost no dataset can answer.
* It is a 20-year panel of *who was on the air, where, on what band, at what minute*.

**The cost is requests, not bytes.** There is no bulk download: one HTTP request per log, against
two volunteer-run sites (`cqww.com` is the World Wide Radio Operators Foundation; ARRL's is a PHP
app). Across all contests and years this is of order 300 k–1 M requests. That makes it an
`OPENINTEL_JOBS=3`-shaped problem — deliberate, documented politeness, a long backfill, and
probably an email first.

## Tier 2 — small, clean, and immediately useful

### FCC ULS amateur licenses — `https://data.fcc.gov/download/pub/uls/complete/l_amat.zip`

The US amateur license database. 197 MB zip → **729 MB** of pipe-delimited `.dat`, **10,562,722
records** across 8 files, regenerated weekly (the copy I pulled says `Sun Oct 11 09:18:07 EDT
2026`). Daily transaction files at `…/uls/daily/l_am_<dow>.zip` for incremental updates.

| file | records | what |
|---|---|---|
| `HD` | 1,697,931 | license header: callsign, status, grant/expiry/cancellation dates |
| `EN` | 1,697,931 | entity: **name and street address** |
| `AM` | 1,695,669 | amateur-specific: operator class, previous callsign |
| `HS` | 5,168,198 | history: every action on every license |
| `CO`, `SC`, `SF`, `LA` | 303,006 | comments, special conditions |

Measured from the current file — license status: 822,954 active, 606,340 expired, 267,771
cancelled, 866 terminated. Operator class: 772,528 Technician, 375,648 General, 301,043 Extra,
96,177 Advanced, 63,488 Novice. Grants run back to 1984.

US Government work, not copyrightable, and the addresses are public record by statute — this is
the database every callsign lookup site is built on.

**But `EN.dat` is 1.7 million people's full names and home addresses**, and this repo has already
decided this question once: PeeringDB's `poc` table is deliberately never loaded and the monitor
asserts no `peeringdb%poc%` table exists. "Legally public" and "we should republish it in bulk
with a SQL interface" are different claims. My recommendation is to load `HD` + `AM` + `HS` —
callsign, class, status, dates, history, which is what makes the data interesting — and from `EN`
take only the state and the first four characters of the ZIP, dropping name and street. That keeps
every aggregate question answerable ("licenses per state over time", "how many Technicians upgrade
and how fast") and republishes nobody's address. It should be the user's call, not mine.

### Canada — `https://apc-cap.ic.gc.ca/datafiles/amateur_delim.zip`

ISED's amateur callsign database. 2.3 MB zip, **92,155 callsigns**, semicolon-delimited, timestamped
`2026-10-16 06:00` — i.e. rebuilt this morning. Same shape and the same privacy question: it carries
`first_name`, `surname`, `address_line`, `city`, `prov_cd`, `postal_code`, plus the qualification
flags (Basic/Morse/Advanced).

Other national registries were probed and are harder: Australia's ACMA RRL download endpoint fails
the TLS/HTTP2 handshake from here and redirects away over HTTP/1.1; `data.gov.au` has 15
radiocommunications datasets but none is the license register. Germany, New Zealand and the
Netherlands publish theirs in formats that need per-country work. US + Canada is 90% of the value
for 10% of the effort.

### Awards programmes — SOTA and POTA

Both open, both JSON/CSV, both tiny, both with activity counts baked in:

| | source | measured |
|---|---|---|
| SOTA summits | `https://storage.sota.org.uk/summitslist.csv` | **182,280 summits**, 25 MB, header says `Date=16/10/2026` |
| POTA parks | `https://api.pota.app/program/parks/US` | **12,994 US parks**, 4.6 MB JSON |

SOTA rows carry `Points`, `ActivationCount`, `ActivationDate`, `ActivationCall` and coordinates;
POTA rows carry `attempts`, `activations`, `qsos`, `grid`. These are reference tables, not fact
tables — the thing that makes them worth having is joining them to the contest logs and spot data.

### Digital voice infrastructure

| | source | measured |
|---|---|---|
| DMR IDs | `https://radioid.net/static/user.csv` | **315,047 rows**: radio id, callsign, name, city, state, country |
| DMR repeaters/hotspots | `https://api.brandmeister.network/v2/device` | **31,947 devices** with lat/lng, hardware, firmware, TX/RX frequencies |

`radioid.net` carries names again, though not addresses. Brandmeister's device list is the only
open, global, geocoded inventory of amateur digital-voice infrastructure I found.

### SatNOGS — `https://db.satnogs.org` / `https://network.satnogs.org`

A global network of volunteer ground stations tracking and decoding satellites, most of them
amateur. **2,839 satellites** in the DB; the station list is 3.5 MB of JSON. This is the natural
companion to `celestrak`: CelesTrak says where a satellite *is*, SatNOGS says who actually heard
it and what it said.

Two problems. The observations API is cursor-paginated at 25 records a page, and there are millions
of observations — that is the `ripe_atlas` measurement-results trap again, and the same answer
applies (load what is bulk-downloadable, document the rest). And `api/telemetry/` and
`api/artifacts/` both return **401**: the decoded frames, which are the interesting part, need an
account.

## Tier 3 — checked, and not loadable

Recorded here so the next person does not re-probe them.

| source | result |
|---|---|
| **PSK Reporter** | `pskreporter.info` and `retrieve.pskreporter.info` both **403** to an anonymous fetch. This is the FT8-era equivalent of RBN and would be the single most valuable addition after WSPR — but bulk access is by arrangement with the operator, not by URL. Worth an email; not worth a scraper. |
| **wspr.live** | Works beautifully, 12.8 B rows, current — and **forbids commercial use**. See above. |
| **APRS** | There is no open bulk archive. `aprs.fi` is an API with per-key rate limits (it answers without a key only to say the key is missing), APRS-IS is a live stream with no history, and `aprs.he.fi` does not resolve. Position history of amateur stations is simply not published in bulk by anyone. |
| **LoTW, Clublog, eQSL, QRZ, HamQTH** | The large QSO databases. All per-callsign lookup or account-gated; none offers bulk. Clublog's `cty.php` returns 403 without an API key. |
| **RepeaterBook** | `api/export.php` returns **401**. Needs a key and the terms restrict redistribution — which is the whole point of this collection. |
| **country-files.com** (DXCC prefixes) | `cty.dat` **403**, `bigcty.zip` **404** — the download paths published on the site do not resolve anonymously. Tiny reference data; not worth fighting for. |
| **ACMA (Australia)** | `web.acma.gov.au/rrl/register_search.download_data` fails the HTTP/2 handshake and 301s into nothing over HTTP/1.1. |
| **HamSCI on Zenodo** | **416 records**, CC-BY-4.0, properly licensed and properly archived — but they are 30–50 GB HDF5 and IQ captures per record (eclipse ionosonde campaigns, Personal Space Weather Station data). Real science, genuinely open, and **not tabular**. Wrong shape for this collection. |
| **KiwiSDR / WebSDR receiver lists** | `http://rx.linkfanel.net/kiwisdr_com.js` is a 934 KB live snapshot of every public KiwiSDR, regenerated hourly. Current state only, no history — the same situation as `celestrak`'s element sets, so the value would be in accumulating it ourselves. Small and cheap if we want it. |
| **AMSAT status** | `amsat.org/status/` is a 340 KB HTML page of crowd-sourced satellite status reports. Scrapeable, low value next to SatNOGS. |
| **DX Summit** | `dxsummit.fi/api/v1/spots` returns recent spots only (13 KB), no archive. |

## What I would build, in order

1. **RBN** — 22 GB, current to yesterday, 18 years deep, stable schema, one file per day. It is the
   smallest of the Tier 1 three and the only one with no blocker: no license ambiguity, no stalled
   archive, no per-record scraping. A `rir_delegations`-shaped loader (generate dates, tolerate
   404s, ledger per month) would do it.
2. **WSPR** — the biggest and most valuable, *after* someone asks WSPRnet about licensing and about
   the stalled archive. Those two questions are one email and they both have to be answered before
   195 GB moves. The loader itself is easy: 219 files, 15 fixed columns, no decoder needed.
3. **FCC ULS + Canada**, with the names and addresses left out, as the callsign dimension table the
   other two join against.
4. **Contest logs** last — the most interesting per row, the most expensive per row, and the one
   that needs a conversation with two volunteer organisations before a backfill starts.

One more note on why WSPR and RBN are worth the trouble. This collection has no space-weather data,
but it is all one fetch away — NOAA SWPC's F10.7 flux and planetary K-index are open JSON
(`services.swpc.noaa.gov`, both 200), and SILSO's full daily sunspot series is a 2.9 MB CSV. Twelve
billion measured radio paths, timestamped to the minute and located at both ends, joined to the
solar cycle that caused them, is a dataset nobody can currently query — and it is three loaders
away.
