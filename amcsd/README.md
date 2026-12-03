# amcsd — American Mineralogist Crystal Structure Database

Every crystal structure in the [AMCSD](https://www.rruff.net/amcsd/), and the X-ray powder pattern
computed from each: about 21,600 structures of some 9,000 minerals and synthetic phases. That covers
every structure published in American Mineralogist, The Canadian Mineralogist, European Journal of
Mineralogy and Physics and Chemistry of Minerals, plus selected sets from other journals going back
to the first X-ray determinations of the 1910s. Each structure has its unit cell, space group, atom
positions and the paper it came from; each pattern its peaks, with Miller indices and the reference
intensity ratio used for quantitative phase analysis.

- Source: the AMCSD's bulk archives `https://www.rruff.net/AMS/zipped_files/cif.zip` (105 MB, one
  CIF file per structure) and `dif.zip` (42 MB, one XPOW powder pattern per structure). They're
  maintained by the RRUFF project at the University of Arizona for the Mineralogical Society of
  America and the Mineralogical Association of Canada.
- License: **none stated**. The site asks only for a citation: Downs, R.T. and Hall-Wallace, M.
  (2003) *The American Mineralogist Crystal Structure Database*. American Mineralogist 88,
  247–250; for the patterns also Downs et al. (1993) American Mineralogist 78, 1104–1107. The
  underlying structures are published scientific results.
- The site sits behind a CAPTCHA, so the files are saved by hand (see "Access" below). The load of
  2026-12-03 is from copies saved that day.
- Updates: by hand, when a new copy is saved; there is no schedule.

## Tables

| Table | Rows | Description |
|---|---|---|
| `amcsd_structures` | 22,030 | one per CIF file: 21,612 AMCSD-standardised structures (`kind = 'standard'`) and 418 author-deposited originals (`kind = 'original'`) |
| `amcsd_powder_patterns` | 21,611 | one per standard structure: the computed X-ray powder pattern (Cu K-alpha1), peaks as parallel arrays |

`amcsd_structures` columns: the AMCSD id, mineral name (empty for synthetic phases) and formula,
the element list, the paper (authors, journal, volume, year, pages, title), the specimen's
locality, cell edges and angles, cell volume and computed density, the Hermann–Mauguin space group
and the crystal system derived from it, symmetry operations, the atom sites as parallel arrays
(label, fractional x/y/z, occupancy, Uiso), and the whole CIF in `cif`. Standard uncertainties are
dropped from numbers (`7.176(3)` → 7.176). Anything not broken out, such as anisotropic
displacement parameters, is in `cif`.

`amcsd_powder_patterns` columns: the AMCSD id, the citation block, cell and space group, the
wavelength, cell volume, density, the absolute-intensity scale and RIR, then per peak 2-theta,
relative intensity, d-spacing, h, k, l and multiplicity, and the whole file in `dif`.

```sql
-- Which minerals could explain peaks at d = 3.34 and 4.26 angstrom (quartz's two strongest)?
SELECT name, amcsd_id, rir
FROM datasets.amcsd_powder_patterns
WHERE arrayExists((d, i) -> abs(d - 3.343) < 0.01 AND i > 50, d_spacing, intensity)
  AND arrayExists((d, i) -> abs(d - 4.257) < 0.01 AND i > 10, d_spacing, intensity)
ORDER BY rir DESC NULLS LAST LIMIT 10
```

## Access: rruff.net is behind a CAPTCHA

The RRUFF project moved from `rruff.info` / `rruff.geo.arizona.edu` to `rruff.net` in 2025; the old
names redirect there or no longer answer. Since about October 2026 every path on `www.rruff.net`,
the zip files and `robots.txt` included, answers HTTP 403 with a "Confirm you are human" page
(*"Automated traffic has been overwhelming this site"*). The gate is the site's own
(`x-odr-gate: challenge`, served by its Apache from `/odr-gate/challenge.php`, from the Open Data
Repository platform RRUFF runs on): a Cloudflare Turnstile widget, with Google reCAPTCHA as the
fallback. Passing it sets a cookie for a while.

The loader does not get around the check. It loads from one of:

- **copies saved by hand**: open the three URLs in a browser, pass the check, save `cif.zip` and
  `dif.zip` into a directory, then run
  `AMCSD_LOCAL_DIR=<dir> lib/run.sh amcsd populate`. The live URLs are recorded in `source_url`,
  the time the copies were saved in `source_time`. This is how the current load was made.
- **the live site**, the default, if the RRUFF team (support@rruff.net) ever lets this collection's
  downloads through. Until then a run without `AMCSD_LOCAL_DIR` stops with an error saying so.
- **the Internet Archive** with `AMCSD_WAYBACK=1`: its newest capture of `cif.zip` (2026-10-21,
  21,720 files). It has no `dif.zip`, so the patterns table is then left as it is.

Every loaded zip is also copied to the dataset's R2 raw prefix, since the origin is hard to reach.

## Source defects, kept as they are

- Every CIF file ends in a bare `END` line, which isn't CIF. The parser drops it. Read as a value,
  it shifts the last loop's columns by one.
- A few files carry a `_database_code_amcsd` one off from the id in their file name (17 in the
  2026-10 archive, 1 in 2026-12; Allantoin `0021517` said `0021518`). `amcsd_id` is from the file
  name, `database_code` is what the file says.
- A few ids have two standardised files under two names (a mineral and a formula, or two mineral
  names), so the key is the file name, not the id.
- Four standard files list atom labels without coordinates (NaCoSO4F and two siblings,
  Mesolite 0021492), so their coordinate arrays are shorter than `atom_label`.
- 173 of the 418 author-deposited originals have no standard file with the same id. That's why
  originals are rows of their own rather than a column of the standard row. An original is parsed
  from its first data block only.
- Files named after a mineral are not all of that mineral at ambient conditions. The AMCSD files
  high-pressure, high-temperature and computed structures under the mineral's name (for example
  a series of carbon polymorphs under "Diamond"), and the paper title says which.
- Powder patterns: 471 files are in an older layout, without multiplicities, cell volume, density
  or RIR (NULL or empty here), and with the atom list printed above the peaks. Two patterns are
  for another wavelength (0.71073 and 1.79). Relative intensities are XPOW's: 1,713 patterns have
  no reflection at exactly 100 (gudmundite 0000020 tops out at 92.6). One file is UTF-8 and one
  Latin-1; both are read as written.

## Not loaded

- `amc.zip`: the same structures as the CIFs in the AMCSD's own text format.
- The RRUFF spectra (Raman, infrared, powder XRD, microprobe) and the RRUFF IMA mineral list. They
  sit behind the same CAPTCHA. See the survey in `docs/materials-dataset-candidates.md`.

## Updates

By hand: save new copies and run populate with `AMCSD_LOCAL_DIR`. Both tables are reloaded whole
through staging tables. The parse counts and the staged counts are checked against each zip's own
file listing before the swap, and a file with fewer than 21,000 entries never replaces a table.
`update/run.sh` is the same thing for the live site and only compares checksums; amcsd is not in
the cron allowlist, since the site would refuse it.
