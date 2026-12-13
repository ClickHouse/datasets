# Open-source intelligence datasets

A survey of 2026-11-28 of what the collection lacked for open-source investigation - who owns
what, who is sanctioned, who pays whom, where conflict happens, what moves on chain and on Tor -
and what came of it. The collection already had a lot of the classic ground: GDELT, ADS-B, AIS,
CelesTrak, BGP/RPKI/PeeringDB, OpenINTEL and reverse DNS, certificate transparency (merklemap),
CVE, OONI, FEC, the CIA reading room, NARA, CourtListener, the Epstein files. Those now carry the
`osint` tag on the site alongside the new ones.

Every endpoint below was probed on 2026-11-28; every loader was tested end to end against the real
source files in clickhouse-local, with its row counts checked against the source's own.

## Added

| Dataset | What | Size | License | Load |
|---|---|---|---|---|
| `opensanctions` | Sanctions, PEPs, wanted lists, debarments from ~470 sources | 3.93 M entities, 38.4 M statements | **CC BY-NC 4.0** (shipped) | light, daily |
| `gleif` | Legal Entity Identifiers, parent relationships, ISIN/BIC/MIC/OpenCorporates mappings | 3.51 M LEIs, 11.3 M mappings | CC0; SWIFT notices for BIC/MIC | light, daily |
| `icij_offshore_leaks` | Panama, Paradise, Pandora, Bahamas and Offshore Leaks | 2.0 M nodes, 3.3 M relationships | ODbL + CC BY-SA 3.0 (shipped) | light, weekly |
| `companies_house` | Every live UK company and the persons-with-significant-control register | 5.7 M companies, 15.3 M PSCs | OGL v3 | light, daily |
| `faa_aircraft_registry` | US civil aircraft register; `icao24` joins `adsb` | 319 k aircraft, 384 k deregistered | public domain | **dropped 2026-12-13**: registry.faa.gov answers 403 to this host, never loaded |
| `nppes` | Every US healthcare provider (NPI registry) | 9.9 M providers | public domain | light, daily check |
| `fara` | Foreign Agents Registration Act registrants, principals, documents | 225 k rows | public domain | light, daily |
| `senate_lda` | Lobbying Disclosure Act filings and LD-203 contributions since 1999 | 2.0 M filings, 677 k LD-203 | public domain | 5 days anonymous, 15 h with a key |
| `usaspending` | Every federal contract and assistance transaction, FY2001 onward | ~250 M rows, 384 GB CSV | public domain | heavy, monthly rebuild |
| `sec_edgar` | EDGAR filing index since 1993, company metadata, Forms 3/4/5, 13F, Form D | ~226 M rows, 26 tables | public domain | medium, daily |
| `uspto_patents` | PatentsView granted and pre-grant tables with full text, assignments | ~2 B rows, 235 GB zips | CC BY 4.0 | heavy; **needs `USPTO_API_KEY`** |
| `ucdp` | UCDP georeferenced events, candidate releases, conflict-level data | 418 k events + 486 k candidate | CC BY 4.0 | light, weekly |
| `icews` | ICEWS coded events 1995-2023 and POLECAT 2018-2024 | 20.4 M + 2.2 M | **research/education only** (shipped); POLECAT CC0 | light, frozen |
| `open_policing` | Stanford Open Policing Project standardized stops, 89 locations | 230 M stops | ODC-BY 1.0 | 2-4 h, static |
| `bitcoin` | Every block, transaction, input and output | 1.5 B tx, 3.6 B inputs, 4.0 B outputs | MIT-0 (AWS Public Blockchain) | heavy, 10-20 h |
| `ethereum` | Blocks, transactions, logs, token transfers, traces, contracts | 3.9 B tx, 19.5 B traces | MIT-0 | heavy, 1.5-3 days |
| `tor_metrics` | Hourly relay consensuses since 2007, server descriptors since 2005, exit lists | ~1.1 B + ~100 M + ~300 M | CC0 | heavy, 12-24 h |
| `abuse_ch` | Feodo Tracker C2 servers, SSLBL certificates and JA3, YARAhub rules | 11.4 k certificates, 8.0 k C2, 2.1 k rules | CC0; per-rule licences for YARA | light, daily |
| `common_crawl_index` | Columnar URL index of every crawl since 2013, plus host/domain ranks | ~400 B rows, ~32 TB Parquet | Common Crawl Terms of Use (shipped) | very heavy, ~4 weeks |

## Corrections to earlier surveys

- **USAspending** was rejected in [government-archive-candidates.md](government-archive-candidates.md)
  because the file index 404'd. `files.usaspending.gov/award_data_archive/` answers an ordinary
  ListBucket; the 404 was `database_download/` without a file name.
- **The Senate LDA site** `lda.senate.gov` was retired on 2026-07-31 and answers 503 to everything;
  the same API is at `https://lda.gov/api/v1/`.

## Needs something from a person

- **USPTO Open Data Portal**: bulk listing and downloads answer 401 without `X-API-KEY`; the key
  needs a USPTO.gov account verified through ID.me. PatentsView's old S3 links answer 403 and
  `bulkdata.uspto.gov` no longer resolves.
- **FAA registry**: `registry.faa.gov` answered 200 to a probe at about 19:00 UTC and 403 to every
  request from this host a few hours later. The loader stops on it; `FAA_ZIP_URL` points it elsewhere.
- **IPinfo Lite** (CC BY-SA 4.0): the download needs a free token.
- **Global Energy Monitor** (CC BY 4.0): every tracker is behind a name/email form that returns
  presigned links; there are no direct links. A listable bucket exists
  (`publicgemdata.nyc3.digitaloceanspaces.com`) but it is GEM's internal map-building area, not a
  release, so it was not used. Needs a request to GEM for bulk access.

## License notes

- **ICEWS** is "research and educational purposes ... may not be used or copied for any commercial
  purposes. All rights reserved." That is stricter than CC BY-NC: it grants no explicit right to
  redistribute. Loaded under the non-commercial policy with the terms shipped; worth a second look.
- **Common Crawl's** terms have no redistribution clause either way, but grant a
  "non-sublicensable" license and reserve all other rights.
- **GLEIF's ISIN (ANNA) and OpenCorporates mapping files** state no license of their own; they are
  treated as covered by GLEIF's CC0 terms of use.

## Blocked on terms or access

ACLED (registration; terms forbid redistribution), Global Terrorism Database (request form,
non-commercial), OpenCorporates (paid bulk), Censys and Shodan (commercial), ICANN CZDS zone files
(no redistribution), Space-Track history (account), WiGLE (account, no bulk), Global Fishing Watch
(login, non-commercial), OpenSky Network (account, research-only terms), Reddit dumps (Reddit's
terms), the Meta Ad Library (token, no bulk), RIR WHOIS (written consent required), abuse.ch's URLhaus,
MalwareBazaar and ThreatFox (the 2026-10-21 terms of use, 3.3 and 7.3: not-for-profit use only, no
copies or derivative works without consent; an earlier note here called them CC0, which they no
longer are - only Feodo Tracker, SSLBL and YARAify are, and those are in `abuse_ch`). The OpenSanctions
dated archives (history before today's snapshot) are for licensed customers only.

## Left out of sources that were loaded

Each README says why. The larger omissions: Tor votes (about 10 B rows), extra-infos and bridge
descriptors; Companies House accounts (iXBRL, 60-day retention) and officers (no free bulk file);
SEC N-PORT and the other DERA data sets; GLEIF's 9,644 historical golden copies (about 1 TB of
mostly repeated rows); the Internet Archive's ~77 historical copies of the FAA registry.
