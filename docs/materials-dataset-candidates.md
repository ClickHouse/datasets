# Open minerals and materials-science datasets

A survey, probed from the writer on 2026-11-29 at the user's request ("Add all datasets from the
list"). Before this the collection's nearest neighbours were `pubchem`, `chembl` and `pdb`; a
first probe on 2026-11-11 had found Materials Project (API key), JARVIS (figshare 403) and COD
(rsync only) out of easy reach. All three turned out to be loadable by another route.

## Added

| Dataset | Source | What one row is | Size | Licence |
|---|---|---|---|---|
| [`omat24`](../omat24/) | Meta FAIR OMat24 | one DFT single point of a bulk crystal (structure, energy, forces, stress) | 112.9 M rows, 206 GB of tarballs | CC BY 4.0 |
| [`open_catalyst`](../open_catalyst/) | Meta FAIR OC20, OC22, ODAC23 | one DFT frame of an adsorbate on a surface or in a MOF | ~400 M frames, 774 GB of archives | CC BY 4.0 |
| [`alexandria`](../alexandria/) | Alexandria (Schmidt et al., ICAMS) | one entry per functional (PBE 3D/2D/1D, PBEsol, SCAN) | 6.76 M rows | CC BY 4.0 |
| [`gnome`](../gnome/) | Google DeepMind GNoME | one confirmed predicted crystal | 554 k + r2SCAN + hull references | **CC BY-NC 4.0** |
| [`oqmd`](../oqmd/) | OQMD v1.8 (Feb 2026) | one material; plus 16 raw tables | 1.41 M materials, 88.9 M atoms | CC BY 4.0 |
| [`materials_project`](../materials_project/) | Materials Project build v2026.09.28 (AWS Open Data) | one material; thermo, elasticity, electrodes, robocrys | 280 k materials | CC BY 4.0; GNoME rows CC BY-NC 4.0 |
| [`jarvis`](../jarvis/) | NIST JARVIS (figshare) | DFT, force-field, superconductor, defect, surface, interface, QE frames | 95 k DFT + 830 k QE | CC BY 4.0 |
| [`nomad`](../nomad/) | NOMAD v1 API | the search-index record of one public entry | 19.4 M entries | CC BY 4.0 |
| [`cod`](../cod/) | Crystallography Open Database (rsync) | one measured crystal structure, CIF kept | 535 k CIFs, 118 GB | CC0 |
| [`usgs_mrds`](../usgs_mrds/) | USGS mrdata.usgs.gov | MRDS deposit sites; long-form rows of 21 deposit databases | 305 k sites, 7.0 M records | public domain |
| [`usgs_minerals`](../usgs_minerals/) | USGS DS140 + DS896 | one statistic of one commodity, country and year | 137 k values | public domain |
| [`mining_footprint`](../mining_footprint/) | Maus et al. v1/v2, Tang & Werner 2023 | one mining-area polygon | 140,537 polygons | CC BY-SA 4.0 / CC BY 4.0 |
| [`msha`](../msha/) | US Mine Safety and Health Administration | mines, inspections, violations, penalties, accidents, production, samples | 20 tables, 18 M rows | public domain |
| [`macrostrat`](../macrostrat/) | Macrostrat API v2 | stratigraphic columns, units, names, fossils, measurements, map polygons | 133 k units, ~4 M polygons | CC BY 4.0 |
| [`georoc`](../georoc/) | GEOROC (DIGIS) precompiled files on GRO.data | one rock or mineral analysis; long table of values | ~5 M samples, 50-60 M values (estimated) | CC BY-SA 4.0 |
| [`earthchem`](../earthchem/) | PetDB 2.0 search API | one PetDB analysis; long table of values | ~756 k analyses, 7.3 M values (estimated) | varying CC, redistribution with citation |
| [`aflow`](../aflow/) | AFLOW AFLUX API | one AFLOW entry, all 209 properties | 2.98 M entries | non-commercial (see below) |

Each dataset's README carries the detail. The findings worth knowing up front:

**Meta FAIR (omat24, open_catalyst).** OMat24 is not on Hugging Face: the ungated `facebook/OMAT24`
repo is a README linking 24 tarballs on dl.fbaipublicfiles.com, whose `.aselmdb` files are LMDB
holding zlib-compressed JSON, not pickle. Open Catalyst is read from its extxyz and ASE ULM
trajectory archives; every relaxation frame is kept, and the S2EF sample sits beside the full
trajectories as a separate `source`. Test splits and the training LMDBs (pickled PyTorch Geometric
objects with withheld or duplicate labels) are not loaded. `s2ef_rattled.tar` and `s2ef_md.tar` are
gzip despite their names.

**Computed crystals (alexandria, gnome, oqmd).** The three share column names (formula, elements,
nsites, spacegroup, lattice, species, positions, energy_per_atom, formation_energy, e_above_hull,
band_gap) so they compare directly. GNoME is **CC BY-NC 4.0** per the bucket's LICENSE (Apache 2.0
covers only the code) and ships under the NC policy; the "2.2 M crystals" were never released,
only the 554 k confirmed. OQMD is loaded from its 21 GB MySQL dump without MySQL, through an awk
splitter and ClickHouse's `MySQLDump` input format; the 94 GB `dos` table is left out.
Alexandria's 136 GB geometry-optimisation trajectories are left out.

**Materials Project, JARVIS.** Materials Project's API needs a key, but the public AWS bucket
`materialsproject-build` holds every build as Delta Lake tables. A glob over a collection picks up
files the Delta log has removed, and ids are base-26 letters since 2026.04 (mp-149 is
`mp-aaaaaaft`). JARVIS's figshare files answer our descriptive User-Agent as of 2026-11-29; the
JSON holds bare NaN/Infinity, and the 2025 dft_3d release has a broken `ehull`.

**NOMAD, COD.** NOMAD is loaded as its search index, all 19.4 M public entries in 64 id-range
shards; the per-entry archive (tens of TB) and atomic positions (OPTIMADE only, a ~2-week sliced
crawl) are left out. COD's HTTP zip and SQL archives have been stuck at 2025-02-09 since a failed
release script, so the rsync mirror is used, with a weekly incremental update by file diff.

**USGS, mining.** `usgs_mrds` holds every mineral-deposit database on mrdata.usgs.gov (MRDS,
ARDF, USMIN topo-map mine features, 18 deposit compilations). `usgs_minerals` holds DS140 (US
supply and demand for ~90 commodities since 1900) and DS896 (world production since 1990). Maus v2
rings run the opposite way to v1; Tang & Werner ship EASE-Grid coordinates, inverted here and
checked against their own areas.

**MSHA, Macrostrat.** MSHA's pipe-delimited files do not double quotes inside fields, mix
Windows-1252 into UTF-8 line by line, and have headers that drift from their definition files.
Macrostrat has no dump; its ~4 M map polygons are harvested a thousand map_ids per request
(~4,600 requests). Map lines exist only as vector tiles and are not loaded.

**Geochemistry (georoc, earthchem).** GEOROC is read from the DIGIS precompiled files: ten
tectonic-setting compilations (2026-09), Minerals (2024-12, 2.45 GiB) and Melt Inclusions, as a
wide sample table with major oxides plus a long values table. Rock Types is skipped as a measured
duplicate of the tectonic files; the GEOROC 2.0 API needs a personal key. GRO.data was barely
reachable on 2026-11-29 (about 15 KB/s), so the loader caches by MD5 and resumes. EarthChem's
Portal and old PetDB were taken offline over PHP vulnerabilities, so SedDB and the portal's
federation cannot be had; PetDB 2.0's search API serves about 756 k analyses in ~260 requests.
Its terms give no single licence ("varying Creative Commons licenses") and allow redistribution
with citation.

**AFLOW.** No bulk export; AFLUX auid-prefix slices with `$paging(0)` fetch all 2.98 M entries in
about 5 h over one connection (offset paging dies at the server's 30 s limit). AFLUX's terms:
"free for scientific, academic and non-commercial purposes. Any other use is prohibited." Not a
CC licence and silent on redistribution; added under the NC policy with `LICENSE-aflow.txt`.

## Built, waiting on a decision

- **`amcsd`** (American Mineralogist Crystal Structure Database, 21,720 CIFs). No licence stated,
  only a citation request. Its host has moved to rruff.net, which since about October 2026 answers
  every automated client with a reCAPTCHA page (HTTP 403). The loader stops on the gate;
  `AMCSD_WAYBACK=1` loads the Internet Archive's 2026-10-21 capture instead, off by default.

## Probed and not added

- **RRUFF** (Raman, infrared, powder XRD, microprobe, IMA mineral list): behind the same rruff.net
  reCAPTCHA; the old hosts rruff.info and rruff.geo.arizona.edu are offline. Wayback has only the
  powder-XRD zips. The only explicit terms cover reference PDFs and require permission for
  redistribution. Route: ask support@rruff.net.
- **Mindat / OpenMindat**: a token API with a bulk `/v1/exports/` endpoint, but the site terms say
  "you are not allowed to copy data from this site for use in any other product or website", and
  OpenMindat says the API data "are not yet licensed for redistribution". Waits on Mindat's
  announced CC release or written permission.
- **BGS World Mineral Statistics**: the OGC API works (410 k rows, 1970-2022), but BGS terms
  require NERC's permission to "provide them to a third party" (ipr@bgs.ac.uk).
- **USGS ScienceBase** answers automated clients with a Cloudflare challenge (HTTP 403,
  `cf-mitigated: challenge`). That keeps out the Mineral Commodity Summaries data releases
  (reserves and current world production), the USMIN critical-mineral deposit CSVs and PP1802.
- **USGS Minerals Yearbook**: legacy `.xls` with a different layout per chapter; not attempted.
- Paid or closed, not probed: ICSD, Pearson's Crystal Data, Cambridge Structural Database,
  SpringerMaterials.
