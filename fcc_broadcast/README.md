# FCC broadcast stations — every US TV, FM and AM station, live, with the CDBS engineering history

The United States' broadcast stations from the FCC, in two parts. A **live directory** of the
roughly 19,000 TV, FM and AM stations that keep an online public inspection file - status, channel,
community, licensee, network and Nielsen market - refreshed weekly. And the **frozen CDBS
snapshot**: the Media Bureau's database of record until broadcast filings moved to LMS in October
2023, with 1.1 million applications back to the 1980s, every FM, TV and AM engineering record,
call sign histories, AM tower arrays and directional antenna patterns. The two join on
`facility_id`, the FCC's permanent id for a station.

- Live directory: <https://publicfiles.fcc.gov/api/service/{tv,fm,am}/facility/getall>, then
  `.../facility/id/<id>` per station
- CDBS: <https://transition.fcc.gov/Bureaus/MB/Databases/cdbs/all-cdbs-files.zip> (177 MB, 55
  files, 1.19 GB unpacked; last generated 2024-01-10, "no longer being updated" since 2023-10-01)
- CDBS layouts: the 11/7/2014 revision of the CDBS readme, from the
  [Wayback Machine](http://web.archive.org/web/20171208005302/http://transition.fcc.gov/Bureaus/MB/Databases/cdbs/_readme.html);
  column descriptions from the FCC's
  [Engineering Data Description](https://transition.fcc.gov/Bureaus/MB/Databases/cdbs/_Engineering_Data_Description.pdf)
- Updates: the directory weekly (Wednesdays); CDBS never - it is frozen
- License: US Government work. The FCC states no license for either source; works of the US
  federal government are not subject to copyright in the United States (17 U.S.C. § 105), and
  broadcast licensing records are public by statute.

## Tables

| Table | Rows | Description |
|---|---|---|
| `fcc_broadcast_facilities` | ~19,000 (18,991 listed on 2026-11-28) | the live directory: one station, as it stands this week |
| `fcc_broadcast_facility_snapshots` | 1 per week | ledger of the directory harvests |
| `fcc_broadcast_cdbs_facility` | 109,812 | every facility CDBS knew, alive or dead |
| `fcc_broadcast_cdbs_application` | 1,124,480 | every application: permits, licenses, renewals, sales |
| `fcc_broadcast_cdbs_app_tracking` | 981,090 | the status and dates of each application |
| `fcc_broadcast_cdbs_call_sign_history` | 147,764 | every call sign each facility has had |
| `fcc_broadcast_cdbs_frn_history` | 139,580 | which FCC Registration Number held each facility, and when |
| `fcc_broadcast_cdbs_fm_eng_data` | 209,371 | FM technical records: site, ERP, height, class |
| `fcc_broadcast_cdbs_tv_eng_data` | 126,641 | TV technical records: site, ERP, height, channel |
| `fcc_broadcast_cdbs_am_eng_data` | 39,321 | AM station-level engineering: class, schedule |
| `fcc_broadcast_cdbs_am_ant_sys` | 91,426 | AM antenna systems, one per pattern (day, night, ...) |
| `fcc_broadcast_cdbs_am_towers` | 114,574 | the towers of each AM array: field ratio, phasing, spacing |
| `fcc_broadcast_cdbs_am_augs` | 60,567 | augmentations of AM directional patterns |
| `fcc_broadcast_cdbs_ant_make` | 112,990 | directional FM/TV antennas by make and model |
| `fcc_broadcast_cdbs_ant_pattern` | 2,180,650 | their relative field by azimuth |
| `fcc_broadcast_cdbs_int_translator` | 130,097 | what each translator rebroadcasts, and how it gets it |
| `fcc_broadcast_cdbs_ownership_report` | 133,026 | ownership reports (Form 323): report-level flags and FRN only |
| `fcc_broadcast_cdbs_ownership_group` | 613,623 | the stations each ownership report covers |
| `fcc_broadcast_cdbs_files` | 16 | ledger: one row per CDBS file loaded |

CDBS counts are exact - they are the record counts of the files, and the monitor holds them to
it. The directory's count is the FCC's own lists on 2026-11-28 (2,314 TV, 11,933 FM, 4,744 AM).

## Names, addresses and contacts are deliberately not here

The same stance as [`fcc_amateur`](../fcc_amateur/README.md): lawfully public is not the same as
republished in bulk behind an anonymous SQL endpoint.

| left out | why |
|---|---|
| CDBS `party.dat`, `app_party.dat`, `fac_party.dat` | names, street addresses, phones and e-mail of licensees, applicants, their lawyers and engineers, and the people who signed each form |
| CDBS `ownership_structure`, `positional_int`, `ownership_other_int`, `ownership_interests`, `ownership_relationships`, `ownership_exemptions`, `ownership_contract` | every officer, director, shareholder and party to a contract, by name, with addresses; `ownership_structure` adds their gender, ethnicity and race |
| `fac_address1`, `fac_address2`, `fac_zip1`, `fac_zip2` of `facility.dat` | the station's mailing address, which for a station held by a person is that person's |
| `lic_name` of `ownership_report.dat` | the licensee's name, often a person's |
| the directory's contacts | main studio street address and phone; the names, titles, e-mails and phones of the staff handling the public file and carriage elections - never even written to disk |
| licensee names that may be a person's | see below |

**The licensee's name** in the live directory is kept when it plainly names an organisation and
withheld otherwise. A broadcast license can be held by an individual, and about a quarter of the
licensees in CDBS are. The rule, in `lib.sh`: keep a name carrying a legal form (LLC, Inc., Corp.),
a public body (University, County, Board), a church or ministry, or the trade itself
(Broadcasting, Media, Radio), unless it also carries a word that marks a person acting in a
capacity (d/b/a, Estate of, Receiver, Trustee). Against the 49,945 licensee parties in CDBS it
keeps 38,081 and withholds 11,864. It errs the safe way: some organisations ("WNET", "CSN
International") are withheld too. `licensee_withheld = 1` says a name exists and is not shown; the
licensee's city and state, the license and the station are all still there. `frn_history` and
`ownership_report.lic_frn` carry the FCC Registration Number, an opaque per-entity id, so "which
stations changed hands" is answerable without names.

The monitor asserts all of it against the live schema: no party or ownership-interest table, no
column named for an address, contact or person, and every licensee name shown passes the rule.

The CDBS zip is **not mirrored** to the bucket's `raw/` prefix, for the same reason: it contains
every table listed above, and `raw/` is public. If the FCC takes it down, the loaded tables are the
copy.

## What is not here because it could not be fetched

**LMS.** Since October 2023 broadcast applications and engineering live in the FCC's Licensing and
Management System, which publishes daily bulk files (`Current_LMS_Dump.zip` on
enterpriseefiling.fcc.gov). That host, and www.fcc.gov, answer this machine with an Akamai "Access
Denied" (403) on every URL tried, over https and http, with and without browser headers
(2026-11-28). So the engineering detail stops at CDBS's last dump, January 2024; the directory is
current but carries no engineering. LMS is the natural next table set if the block lifts.

## CDBS tables not loaded

Of the 55 files, 16 are loaded. Besides the personal-data tables above, left out to keep the scope
sensible (all have known layouts and could be added the same way): the DTV transition tables
(`dtv_*`), the application indicator checklists (`fm_`, `tv_`, `gen_`, `lic_app_indicators`,
`legal_qualification`), elevation patterns, `intl_tracking`, `nce_factors`, `legal`, `altc_group`,
`if_*`, `renewal_translator_group`, `supp_facility`, the comment files and the white-space (`ws_*`)
files.

## Querying

```sql
-- Every FM station on air today, its licensee, and its transmitter as of CDBS's last snapshot.
SELECT f.callsign, f.licensee, e.station_class, e.horiz_erp, e.latitude, e.longitude
FROM datasets.fcc_broadcast_facilities AS f
JOIN datasets.fcc_broadcast_cdbs_fm_eng_data AS e USING facility_id
WHERE f.service = 'fm' AND e.eng_record_type = 'C'
LIMIT 10;
```

- `facility_id` joins everything: directory to CDBS facility, applications, engineering, call
  signs. `application_id` joins an application to its tracking, engineering and ownership rows.
- Engineering tables keep superseded records: `eng_record_type = 'C'` is current, `'A'` archived.
  A facility has one engineering row per application, so pick the granted one
  (`app_tracking.app_status`) or the latest.
- `latitude`/`longitude` on `fm_eng_data`, `tv_eng_data` and `am_ant_sys` are computed from the
  filed degrees, minutes and seconds (mostly NAD27; the difference from WGS84 is tens of metres).
- `call_sign_history.callsign_seq_id` 1 is the oldest call sign recorded; the highest is the call
  held in January 2024.

More in [`queries/`](queries/).

## Quirks, kept as published

- CDBS's readme as the FCC serves it today is the 4/1/2008 revision, which documents 27 of the 30
  fields of `facility.dat`, 15 of the 26 of `application.dat`, and nothing for sixteen files. The
  11/7/2014 revision (on the Wayback Machine; the FCC since reverted the page) matches the field
  count of all 55 files exactly, and is what `cdbs_layouts.tsv` holds. Before each table is
  loaded, every typed column is checked to parse - ids as integers, dates as `MM/DD/YYYY` - and
  the load refuses a file that does not.
- Every CDBS record ends with a `^` field and a final `|`, and lines end in CRLF.
- Dates are `MM/DD/YYYY`, loaded as `Date32` (CDBS has dates back to 1900). A handful are typos
  outside 1900-2299 (a call sign effective in 3017, a cut-off date in 9696) and load as `NULL`.
- A few CDBS facility ids are negative (-1, -2, -3): placeholder records for Canada, Mexico and
  the Virgin Islands, kept.
- The directory's `frequency` for TV is the lower edge of the channel in MHz, and empty for many
  low-power stations; `rf_channel` is 0 for AM.

## Loading

```
fcc_broadcast/populate/run.sh     # CDBS once (minutes), then the directory (~19,000 requests, ~80 min)
fcc_broadcast/update/run.sh       # weekly: the directory only, replaced whole
```

The directory is fetched by `harvest.py` with two workers at about four requests a second, retrying
429 and 5xx; five refusals (403) in a row stop it with the table unchanged, and more than 0.5%
failed requests or 1% unknown facilities do too. Each CDBS table and each directory harvest is
loaded into a staging table and swapped in whole, then recorded in its ledger, so an interrupted
run repeats work rather than duplicating it. `FCC_FORCE=1` reloads what the ledgers say is
already loaded; `CDBS_TABLES`, `FCC_CDBS_ZIP` and `FCC_PF_LIMIT` narrow a run for smoke tests.
