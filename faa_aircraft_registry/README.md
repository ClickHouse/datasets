# faa_aircraft_registry — every aircraft on the US civil register, and who owns it

The FAA's Releasable Aircraft Database: all 319,000 aircraft on the US civil register with their
owner, address, make and model, year, airworthiness class and Mode S transponder address, plus
384,000 cancelled registrations going back to the 1920s, the aircraft and engine code books,
reserved N-numbers, dealer certificates and recent lien and ownership filings. The transponder
address is written the way ADS-B receivers report it, so the register joins straight onto the
[adsb](../adsb/README.md) dataset's position reports: who owns the aircraft that were flying.

- Source: FAA Civil Aviation Registry, [Releasable Aircraft Database
  Download](https://www.faa.gov/licenses_certificates/aircraft_certification/aircraft_registry/releasable_aircraft_download),
  <https://registry.faa.gov/database/ReleasableAircraft.zip>; layout in
  [ardata.pdf](https://registry.faa.gov/database/ardata.pdf)
- License: public domain — a work of the US government
  ([17 U.S.C. 105](https://www.law.cornell.edu/uscode/text/17/105)), published by the FAA for
  download without conditions
- Updates: daily; the FAA regenerates the files every night at 23:30 US Central

## Tables

| Table | Rows | Description |
|---|---|---|
| `faa_aircraft` | 318,990 | MASTER: one row per registration on the register |
| `faa_deregistered` | 383,755 | DEREG: one row per cancelled registration, with cancel date and export country |
| `faa_aircraft_models` | 94,207 | ACFTREF: aircraft manufacturer/model/series code book |
| `faa_engines` | 4,753 | ENGINE: engine manufacturer/model code book |
| `faa_reserved` | 125,548 | RESERVED: N-numbers held for someone before an aircraft carries them |
| `faa_dealers` | 12,483 | DEALER: dealer's aircraft registration certificates |
| `faa_documents` | 7,713 | DOCINDEX: recent bills of sale, liens and releases filed for recordation |
| `faa_registry_builds` | 7 per build | which files each daily build loaded, with the FAA's record counts |

Row counts are of the files of 2026-11-10.

## Joining to ADS-B

`faa_aircraft.icao24` is the Mode S address as six lower-case hex digits — the form of
`planes.icao` in the adsb dataset (readsb writes it that way; non-ICAO addresses there start with
`~` and simply do not match). US civil addresses are the block `a00001`–`adf7c7`.

```sql
SELECT a.registrant_type, count() AS flying
FROM (SELECT DISTINCT icao FROM planes_sample100 WHERE date = '2026-11-18') AS f
JOIN faa_aircraft AS a ON a.icao24 = f.icao
GROUP BY a.registrant_type ORDER BY flying DESC
```

[queries/02](queries/02_who_was_flying.sql) sets that against the size of each owner group on
the register. Registration (`N12345`) is also in `faa_aircraft.registration`, to match `planes.r`,
but the address is the better key: it is what the transponder actually sends.

## Codes

Decoded into words at load, from ardata.pdf: `registrant_type`, `aircraft_type`, `engine_type`,
`airworthiness_class`, `region`, and the code-book columns. A code the documentation does not list
is kept as the code itself, and the monitor flags it. Kept as written:

`status_code` — `V` valid (307,000 of 319,000), `R` registration pending, `M` assigned to a
manufacturer under its dealer certificate, `T` valid from a trainee, `N` non-citizen corporation
that has not returned its flight-hour report, `2`/`3`/`4` N-number assigned but not yet registered
(ordinary, amateur-built, import), `7` sale reported, `10`–`12` assigned and pending cancellation,
`13`/`27` registration expired, `14`/`15`/`24`/`25`/`26`/`28` renewal notices sent, `16`–`23`/`29`
the pending-cancellation states. The full list is in ardata.pdf.

`certification` — the airworthiness class in the first character (decoded in
`airworthiness_class`) followed by up to six approved-operation codes, whose meaning depends on
the class: for experimental aircraft `2` is amateur-built and `4` racing, for restricted `1` is
agriculture.

`reservation_type` (faa_reserved) — `AA` reserved without fee, `FP` fee paid, `FN` fee paid with
expiry notice sent, `MF`/`MT` reserved to a manufacturer, `HD` two-year hold after a cancellation,
`NC`/`NN`/`CN`/`CE` number change in process, notified, or expired.

## What is not in it

- **Withheld owners.** Since 2024 an owner may ask, under 49 U.S.C. 44114(b), for their name and
  address to be withheld from public FAA sites. Those registrations stay in the file with the name
  and address blank — about 3,700 valid registrations in November 2026. The document index no
  longer publishes party names at all.
- **History.** The FAA publishes only the current files; there is no archive of past snapshots.
  `faa_deregistered` is the history the FAA itself keeps — every cancelled registration with its
  owner at cancellation — so ownership changes that ended a registration are there, but an owner
  change that kept the same N-number shows only as the current owner. The Internet Archive holds
  about 77 distinct copies of the zip since 2016, irregularly spaced; they are not loaded.
- **The document index** is a window of recent filings (7,700 rows), not the registry's whole
  recordation history.

## How the load works

Every table is a straight copy of one file, so a build reads all seven and replaces all seven;
nothing is appended, nothing can double. The update downloads the zip each morning, compares the
date of `MASTER.txt` inside it with the last build, and if it is new, checks every file, stages
every table, and swaps them in only once all seven are staged and counted — a failure part-way
leaves yesterday's register in place rather than two days mixed.

The files look like CSV and are not: they are fixed-width records with a comma in every gap.
A field can contain a comma (a city written `NASSAU, NP` in DEREG) or a double quote (the model
`BABY ACE "D"`), either of which throws a CSV reader off by a column or by many lines. So each
line is read whole and cut at the documented positions — by characters, since a handful of names
are UTF-8. Every line of every file is checked first for its exact length and for a comma at each
delimiter position, and the header of each file is compared verbatim; a layout change upstream
(ardata.pdf records one, a column added to DOCINDEX in 2024) stops the build rather than shifting
columns. Up to 20 malformed lines per file are skipped and counted in `faa_registry_builds`.

**registry.faa.gov refuses some networks.** Its CDN (Akamai) answers HTTP 403 to every request
from the machine this collection runs on, whatever the User-Agent, while other FAA hosts answer
normally. The loader stops with that message rather than loading nothing; `FAA_ZIP_URL` points it
at another copy of the zip.
