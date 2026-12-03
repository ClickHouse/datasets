# nppes — every US health care provider, from the NPI registry

Every National Provider Identifier CMS has ever issued: 9.9 million doctors, nurses,
pharmacists, therapists, counselors, and the hospitals, clinics, pharmacies, labs and suppliers
they work for, with their credentials, specialties, state licenses, practice addresses, other
names, secondary locations and the electronic endpoints (Direct mailboxes, FHIR servers) at which
they receive records. Anyone who bills a US health plan electronically must have an NPI, so this
is close to a census of who provides care in the United States, and where.

- Source: CMS, National Plan and Provider Enumeration System, [NPI
  Files](https://download.cms.gov/nppes/NPI_Files.html) — the monthly full file and the weekly
  incremental files, version 2
- License: public domain — a work of the US government, released for public download under the
  NPPES Data Dissemination Notice (CMS-6060-N, 72 FR 30011, 30 May 2007)
- Updates: daily check; CMS posts a weekly file every Monday and a new monthly file in the first
  days of each month

## Tables

| Table | Rows | Description |
|---|---|---|
| `nppes_providers` | 9,922,896 | one row per NPI: names, credential, addresses, taxonomies and licenses, identifiers, dates |
| `nppes_practice_locations` | 1,297,169 | secondary practice locations, beyond the primary one in `nppes_providers` |
| `nppes_other_names` | 868,509 | additional names of organisations: doing-business-as, former legal names |
| `nppes_endpoints` | 611,655 | Direct addresses, FHIR, CONNECT, SOAP and other URLs at which an NPI receives health information |
| `nppes_files` | ~16 per build | which CMS files each build read, with each file's own row count and what it contributed |

Row counts are of the November 2026 monthly file (to 2026-11-02) with the three weekly files to
2026-11-22 applied.

## The shape of the provider table

CMS's file has 330 columns. Most of them are two repeating groups: fifteen taxonomy slots
(taxonomy code, license number, license state, primary switch, and a group taxonomy in a separate
block) and fifty "other identifier" slots (identifier, type, state, issuer). Here each group is a
set of parallel arrays holding only the filled slots, so the table has 65 columns:

```sql
SELECT npi, t.1 AS taxonomy, t.2 AS license, t.3 AS state, t.4 AS is_primary
FROM nppes_providers
ARRAY JOIN arrayZip(taxonomy_codes, taxonomy_licenses, taxonomy_license_states, taxonomy_primary) AS t
WHERE npi = 1922074434   -- Mayo Clinic
```

`primary_taxonomy` is the code marked primary (or the only one). Taxonomy codes are from the
[NUCC Health Care Provider Taxonomy](https://www.nucc.org/index.php/code-sets-mainmenu-41/provider-taxonomy-mainmenu-40);
their names are not included, because the NUCC code set requires a license for commercial
use. The first characters carry the broad class — `207`/`208` physicians, `363L` nurse
practitioners, `363A` physician assistants, `1835` pharmacists, `3902` students in training,
`282N` general acute care hospitals, `3336` pharmacies.

Other codes, from CMS's code values document: `entity_type` Individual or Organization (empty for
a deactivated NPI); `sex` M, F, or U/X undisclosed; `is_sole_proprietor` and
`is_organization_subpart` Y/N; `other_id_types` 01 other, 05 Medicaid.

## What is not in it

- **Deactivated NPIs carry only their date.** CMS publishes them — 362,000 — with every field
  but the NPI and the deactivation date blank, and does not disseminate the reason. CMS also
  publishes a monthly Deactivated NPI Report (an XLSX of NPI and date); it is not loaded, because
  the same deactivations are already in the provider file and in the weekly files.
- **Masked and suppressed numbers.** CMS masks SSNs, ITINs and EINs that providers typed into
  identifier or license fields (`$$$$$$$$$`, `*********`, `=========`) and suppresses the EIN and
  the parent organisation's TIN altogether (`<UNAVAIL>`).
- **History.** Each monthly file replaces the last; CMS keeps no archive of past months. What the
  table holds is the registry as of the newest weekly file. `enumeration_date`,
  `last_update_date`, `deactivation_date` and `reactivation_date` are the history there is.
- **Taxonomy names** (see above), and the NPPES API, which serves the same records one at a time.

## How the load works

A build is the newest monthly file with every weekly file published after it applied on top, and
it rebuilds all four tables through staging tables and swaps them in: one minute of reading,
since clickhouse-local reads the 12 GB provider CSV straight out of the 1.1 GB zip, and a replace
cannot double anything. The daily update asks the download page which files exist and rebuilds
only when the set has changed.

An NPI that appears in a weekly file takes its record from the newest weekly file that lists it.
The three reference tables are resolved the same way but kind by kind: a weekly file's reference
rows are a complete set for each NPI it carries them for — removals arrive as smaller sets — but
it does not carry them for every NPI it updates. Of 4,039 updated NPIs that had secondary
locations in the November file, 626 came with none in the next weekly file; reading that as "all
removed" would have dropped real locations, so an NPI keeps its older rows until a file supplies
new ones, and the next monthly file settles any removal.

Every column is read by position as a String and converted explicitly, after the header of every
file in every zip is compared verbatim with the expected one; dates are `MM/DD/YYYY` and parsed
with that format. `nppes_files` records each source file's own row count beside what survived
into the table, and the monitor reconciles both against the tables, checks every NPI's Luhn check
digit, and checks the taxonomy and identifier arrays are parallel.

Insert blocks are kept to 500,000 rows and 256 MB with one insert thread, because the rows are
wide and the writer's memory is shared.
