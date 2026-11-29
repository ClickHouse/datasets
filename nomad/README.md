# nomad — every public entry in the NOMAD materials-science repository, 19.4 million calculations

[NOMAD](https://nomad-lab.eu) is the largest open repository of computational materials science,
run by the FAIRmat consortium (Humboldt-Universität zu Berlin, Max Planck Computing and Data
Facility and partners). Researchers upload the input and output files of their DFT, GW,
molecular-dynamics and other calculations - and increasingly experiments - and NOMAD parses them
with one parser per code into a common schema. It also mirrors the big computed databases: all of
AFLOW (6.8 M entries), Alexandria (6.0 M), OQMD (0.6 M) and the Materials Project.

This table is NOMAD's search-index record for each public entry: the upload and its authors, the
code and parser, the material (formula, elements, symmetry, prototype), the method (functional,
basis set, workflow) and a summary of the results (lattice of the original structure, band gaps,
geometry-optimisation convergence, and which properties were extracted).

- Source: the NOMAD v1 API, `POST https://nomad-lab.eu/prod/v1/api/v1/entries/query` with
  `owner=public`, paged with `page_after_value`
- Coverage: every public entry (19,425,997 on 2026-11-29). Embargoed and unpublished entries are
  not visible to the API without an account and are not here
- Updates: monthly full rebuild (the 3rd, 02:00 UTC)
- Licence: **CC BY 4.0** - NOMAD's terms: all data published in NOMAD is licensed under CC BY 4.0
  ([terms](https://nomad-lab.eu/nomad-lab/terms.html)). Credit the uploaders (`authors`) and, for
  mirrored databases, the database (`references` carries the papers they ask to be cited)

## Table

| Table | Rows | Description |
|---|---|---|
| `nomad_entries` | ~19.4 M | one row per public entry; typed columns for material, method and result summary, plus `raw`, the record as the API returned it |

`entry_id` opens at `https://nomad-lab.eu/prod/v1/gui/entry/id/<entry_id>`; the full archive of an
entry is `https://nomad-lab.eu/prod/v1/api/v1/entries/<entry_id>/archive`. `material_id` groups
entries of the same structure across uploads and codes - the natural key for comparing codes or
functionals on one material (`queries/04_band_gap_by_functional.sql`).

**Units.** NOMAD stores SI units. The typed columns are converted: lengths in angstrom, volumes in
cubic angstrom, angles in degrees, energies (band gaps, final energy difference) in eV and forces
in eV/angstrom. `raw` is untouched, so it is in metres, radians, joules and newtons.

## How it is loaded

The API serves up to 10,000 entries a page. A page with the fields loaded here is ~25 MB of JSON
(~5 MB gzipped) and takes the server ~23 s on one connection, ~36 s each with three in parallel
(measured 2026-11-29): one connection would take ~12 h, three take **~6-7 h**. To run in
parallel, the id space is cut into 64 shards by the first character of `entry_id` (URL-safe
base64; ~300 k entries each) and each shard is paged on its own with a range query.

Each shard is fetched to a local gzipped file, checked against the count the API gives for it
(within 0.2%, because uploads land while it is paged), inserted into a staging table under a query
id derived from the shard, and recorded in a ledger. The build is resumable. When every shard is
in, the total is checked against the API's count for all public entries and the staging table is
swapped in whole - so a deleted entry disappears at the next monthly rebuild.

Measured size: 19.4 M rows; the fetched JSON is ~0.45 kB per entry gzipped (~8.5 GB for all,
streamed and deleted shard by shard), ~2.5 kB uncompressed.

## What is not here

- **The archive** - the parsed calculation itself: total energies per step, forces, stresses,
  atomic positions, eigenvalues, DOS, band structures, phonons, MD trajectories. It is served per
  entry (`/entries/{id}/archive`, or `/entries/archive/query` in pages) at 30 kB to many MB per
  entry; for 19.4 M entries that is tens of terabytes of JSON at a request per few entries,
  weeks of crawling against one university-hosted service. Not loaded. The per-entry summaries
  that *are* in the search index (lattice, band gaps, convergence, the list of available
  properties) are.
- **Atomic positions.** Not in the search index (`structure_original.cartesian_site_positions`
  is not a searchable quantity). NOMAD's OPTIMADE endpoint
  (`/prod/v1/optimade/v1/structures`, 18.8 M structures) has them, but caps `page_limit` at 500
  and `page_offset + page_limit` at 10,000, so the whole set would need ~2,000 filter-defined
  slices at ~30 kB per structure: ~14 days on one connection. Left for a follow-up.
- **Raw uploaded files** (the codes' own output). Hundreds of terabytes; out of scope.

## Traps found

- `results.material.symmetry`, `results.method` and other sections cannot be named in
  `required.include` - only leaf quantities or a `section.*` wildcard; a section name returns
  `422 ... is not a doc quantity`.
- Timestamps come both with and without a time zone (`2022-01-07T16:39:19.095000` and
  `2024-12-20T02:10:41.353000+00:00`); both are UTC.
- `origin` is the external database's name for mirrored data and otherwise the uploader's name,
  so Alexandria appears as `Miguel Marques`. `dataset_names` (`Alexandria PBE`) is the better
  handle for it.
- `publish_time` is NULL on many older entries, which predate the field; use
  `upload_create_time`.
- AFLOW's entries carry its primitive cells as AFLOW wrote them: a trigonal cell with
  alpha = beta = gamma = 16.8 degrees is a real AFLOW cell, not a conversion error.
