# OpenINTEL — the same DNS questions asked of the whole namespace, every day since 2016

Daily active DNS measurements of a large part of the global namespace, since 2016. Every day
OpenINTEL asks the same questions of millions of domain names — A, AAAA, MX, NS, TXT, DS, DNSKEY,
CAA, TLSA and more — and keeps the answers. The result is the longest consistent time series of what
the DNS actually contained that anyone publishes, and it is the dataset behind a decade of DNS
research.

About 25 TB of it is open access, and all of it is here: ~1 trillion DNS records across every zone
and top list they publish openly, plus the registry-level reverse DNS and WHOIS from
[rir-data.org](https://rir-data.org/) and the prefix and AS top lists.

## License, attribution, and the bit you have to read

The data is **CC BY-NC-SA 4.0**: non-commercial, share-alike, attribution required. OpenINTEL's terms
also require that any redistribution carry an unmodified copy of them, so they are in
[`LICENSE-openintel.txt`](LICENSE-openintel.txt) next to this file. Read them before you use this.

If you use this data, you must include this attribution:

> "The research leading to these results was made possible by OpenINTEL (https://www.openintel.nl/),
> a joint project of the University of Twente, SIDN, NLnet Labs and SURF."

And if you publish research using it, you must cite — depending on which part you used:

- in general: van Rijswijk-Deij, R., Jonker, M., Sperotto, A., & Pras, A. (2016). *A High-Performance,
  Scalable Infrastructure for Large-Scale Active DNS Measurements.* IEEE JSAC 34(7), 1877–1888.
  <https://doi.org/10.1109/JSAC.2016.2558918>
- for the RIR-level tables: Arouna, A., Livadariu, I., & Jonker, M. (2023). *Lowering the Barriers to
  Working with Public RIR-Level Data.* ANRW '23, 24–26. <https://doi.org/10.1145/3606464.3606473>
- for the prefix and AS top lists: Kastanakis, S., Fontein, R., Khadka, S.K., Jaw, E., Hesselman, C.,
  & Jonker, M. (2026). *Prefix Top Lists Reloaded: A Temporal Prefix Ranking Dataset.* PAM 2026, 3–16.
  <https://doi.org/10.1007/978-3-032-18268-5_1>

- Source: <https://openintel.nl/data/>, taken from their object storage at `object.openintel.nl`
- Updates: daily — OpenINTEL publishes each day's measurement the following night

## What is here, and what is not

OpenINTEL measures far more than it can publish. The .com, .net and .org zones, and the ~1,200 new
gTLDs, come from registries under agreements that do not allow redistribution, and are marked
*Closed* on their site; so are several ccTLDs. None of that is here, and none of it can be. What is
open, and therefore what these tables hold:

| Measurement | Since | What it covers |
|---|---|---|
| `.se`, `.nu` | 2016-06 | the Swedish registry's two zones, in full, every day |
| `.ch`, `.li` | 2020-05 | likewise for Switzerland and Liechtenstein |
| `.fr` | 2022-08 | and France |
| `.sk`, `.ee` | 2019–2022 | Slovakia and Estonia |
| `.gov`, `.fed.us` | 2017-05 | US federal domains, from the government's own list |
| root zone | 2022-08 | the root, daily |
| Alexa Top 1M | 2016-01 → 2023-05 | retired when Alexa was |
| Cisco Umbrella Top 1M | 2019-01 | fully qualified names |
| Tranco Top 1M | 2022-08 | apex names |
| Cloudflare Radar Top 1M | 2022-10 | apex names |
| Majestic Million | 2025-03 | fully qualified |
| Google CrUX | 2025-03 | per country and global |

## Tables

| Table | Rows | What one row is |
|---|---|---|
| [`openintel_fdns`](openintel_fdns.sql) | ~1 T | one DNS record returned by one query on one day |
| [`openintel_rir_whois`](openintel_rir_whois.sql) | billions | one registry object: who an address range belongs to |
| [`openintel_rir_rdns`](openintel_rir_rdns.sql) | billions | one delegation's reverse zone and what it holds |
| [`openintel_cctld_domains`](openintel_cctld_domains.sql) | billions | one domain name present under a ccTLD on one day |
| [`openintel_prefix_top_lists`](openintel_prefix_top_lists.sql) | millions | one BGP prefix's rank for one week |
| [`openintel_as_top_lists`](openintel_as_top_lists.sql) | millions | one autonomous system's rank for one week |
| [`openintel_loads`](openintel_loads.sql) | thousands | one month of one measurement, once it is in — the coverage map |

## The shape of openintel_fdns

It is one very wide, very sparse table, and that is OpenINTEL's design rather than ours: a row is a
resource record, and the column it lands in depends on its type. An A record fills `ip4_address`; an
MX fills `mx_address` and `mx_preference`; a DNSKEY fills a dozen `dnskey_*` columns. Everything else
in that row is empty. So a query almost always starts by naming a record type:

```sql
SELECT ip4_address FROM openintel_fdns
WHERE source = 'se' AND date = '2024-06-01' AND response_type = 'A' AND query_name = 'sunet.se.';
```

Three things worth knowing:

- **Names are fully qualified with the trailing dot**, as they are on the wire: `'sunet.se.'`, not
  `'sunet.se'`.
- **`response_type` is not `query_type`.** Ask for an A record and you may get a CNAME; both rows are
  there, and `section` says whether the record was in the answer, authority or additional section.
- **The schema has grown**, from 70 columns in the 2016 Alexa runs to 100 today. A column that a
  file predates reads as empty rather than as an error. The source has every column nullable; here
  absent is the empty string or zero, so queries do not need `ifNull()` everywhere.

`basis`, `source`, `list_country` and `date` are ours, taken from the object's path: which
measurement a row came from and which day's run it belongs to.

## Loading it

```bash
./openintel/populate/run.sh                          # all of it - weeks of work
OPENINTEL_JOBS=6 OPENINTEL_UNITS=50 ./openintel/populate/run.sh
OPENINTEL_RECENT=1 ./openintel/populate/run.sh       # just this month and last
```

Nothing is staged on disk: their object storage speaks S3 anonymously, so ClickHouse reads the
Parquet and JSON straight out of it with `s3(..., NOSIGN, ...)` and writes into the tables.

A unit of work is **one month of one measurement** — except the month still being written, which
gains a day every night: re-reading 60 GB of `.se` to pick up one of them is exactly the undue load
OpenINTEL's terms ask us not to cause, so the current month is loaded a day at a time, and a month
begun that way is finished that way. Nothing is ever read twice.

An insert that dies halfway has still committed the blocks it got through. There are no partitions
here to wipe — they cost more than they were worth, see the top-level README — so the parts that
insert created are dropped by name instead, and the next pass starts the unit cleanly.

`OPENINTEL_JOBS` defaults to **3**. This is a university's server, not a CDN, and their terms ask
for restraint; the ceiling on how fast this can go is politeness rather than bandwidth.

To see how far it has got:

```sql
SELECT dataset, count() AS units, formatReadableSize(sum(bytes)) AS read,
       formatReadableQuantity(sum(rows)) AS rows
FROM openintel_loads FINAL GROUP BY dataset ORDER BY sum(bytes) DESC;
```

## Attach

```sql
-- the whole collection (see the top-level README for the disk configuration)
ATTACH DATABASE datasets UUID 'e053c139-f7b8-4c82-acb7-6b259c5b19e8' ENGINE = Atomic
SETTINGS disk = 'datasets', lazy_load_tables = true;
```

or a single table with `./attach.sh table openintel_fdns`.

## Example queries

See [`queries/`](queries/).
