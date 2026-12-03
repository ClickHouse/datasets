# amcsd — American Mineralogist Crystal Structure Database

Every crystal structure in the [AMCSD](https://www.rruff.net/amcsd/): about 21,500 structures of
some 9,000 minerals and synthetic phases. That covers every structure published in American
Mineralogist, The Canadian Mineralogist, European Journal of Mineralogy and Physics and Chemistry of
Minerals, plus selected sets from other journals going back to the first X-ray determinations of
the 1910s. Each structure has its unit cell, space group, atom positions and the paper it came from.

- Source: the AMCSD's bulk archive `https://www.rruff.net/AMS/zipped_files/cif.zip` (~65 MB, one
  CIF file per structure). It's maintained by the RRUFF project at the University of Arizona for
  the Mineralogical Society of America and the Mineralogical Association of Canada.
- License: **none stated**. The site asks only for a citation: Downs, R.T. and Hall-Wallace, M.
  (2003) *The American Mineralogist Crystal Structure Database*. American Mineralogist 88,
  247–250. The underlying structures are published scientific results. Loading this depends on
  the user's say-so.
- **Currently not loadable from the source.** See "Access" below.
- Updates: monthly check, reloaded whole when the archive changes.

## Table

| Table | Rows | Description |
|---|---|---|
| `amcsd_structures` | 21,720 | one per CIF file: 21,502 AMCSD-standardised structures (`kind = 'standard'`) and 218 author-deposited originals (`kind = 'original'`) |

Columns: the AMCSD id, mineral name (empty for synthetic phases) and formula, the element list,
the paper (authors, journal, volume, year, pages, title), the specimen's locality, cell edges and
angles, cell volume and computed density, the Hermann–Mauguin space group and the crystal system
derived from it, symmetry operations, the atom sites as parallel arrays (label, fractional x/y/z,
occupancy, Uiso), and the whole CIF in `cif`. Standard uncertainties are dropped from numbers
(`7.176(3)` → 7.176). Anything not broken out, such as anisotropic displacement parameters, is in
`cif`.

```sql
SELECT mineral, count() AS structures, min(year), max(year)
FROM datasets.amcsd_structures
WHERE kind = 'standard' AND mineral != ''
GROUP BY mineral ORDER BY structures DESC LIMIT 10
```

## Access: rruff.net is behind a CAPTCHA

The RRUFF project moved from `rruff.info` / `rruff.geo.arizona.edu` to `rruff.net` in 2025. The
old hosts no longer accept connections. By October 2026 all of rruff.net (and its Open Data
Repository at odr.io), the zip files included, answered every request with HTTP 403 and a
reCAPTCHA page: *"Automated traffic has been overwhelming this site, so visitors are asked to
confirm they're human."* The loader does not try to get around that. While the gate is up it
stops with an error saying so.

Two ways forward, both the user's decision:

- ask the RRUFF team (support@rruff.net) to allow this collection's downloads. The live path then
  works with no change;
- run with `AMCSD_WAYBACK=1`, which loads the newest Internet Archive capture of the same
  `cif.zip` (2026-10-21, 21,720 files, verified to parse completely) and records the capture in
  `source_url` / `source_time`.

## Source defects, kept as they are

- Every file ends in a bare `END` line, which isn't CIF. The parser drops it. Read as a value,
  it shifts the last loop's columns by one.
- 17 files carry a `_database_code_amcsd` one off from the id in their file name (Allantoin
  `0021517` says `0021518`). `amcsd_id` is from the file name, `database_code` is what the file
  says.
- Four ids have two standardised files under two names (a mineral and a formula, or two mineral
  names), so the key is the file name, not the id.
- Four standard files list atom labels without coordinates (NaCoSO4F and two siblings,
  Mesolite 0021492), so their coordinate arrays are shorter than `atom_label`.
- 69 of the 218 author-deposited originals have no standard file with the same id. That's why
  originals are rows of their own rather than a column of the standard row. An original is parsed
  from its first data block only.
- Files named after a mineral are not all of that mineral at ambient conditions. The AMCSD files
  high-pressure, high-temperature and computed structures under the mineral's name (for example
  a series of carbon polymorphs under "Diamond"), and the paper title says which.

## Not loaded

- `amc.zip`: the same structures in the AMCSD's own text format.
- `dif.zip`: powder diffraction patterns computed from the CIFs. They're derived data, and
  there's no Internet Archive copy.
- The RRUFF spectra (Raman, infrared, powder XRD, microprobe) and the RRUFF IMA mineral list. They
  sit behind the same CAPTCHA with no archived copy of most of the files. See the survey in
  `docs/materials-dataset-candidates.md`.

## Updates

Monthly on the 9th: download `cif.zip`, compare its sha256 with the last load's, and reload the
table whole through a staging table when it has changed. The parse count and the staged count are
both checked against the zip's own file listing before the swap. A file with fewer than 21,000
CIFs never replaces the table.
