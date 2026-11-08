# Gaia DR3 — the position, motion, distance and colour of 1.81 billion stars

The position, motion, distance and colour of **1.81 billion stars**, measured by ESA's Gaia
spacecraft between 2014 and 2017. It is the catalogue modern astronomy measures the Milky Way
against: before Gaia, good parallaxes existed for a few thousand stars; Gaia has them for more than
a billion.

- Source: <https://cdn.gea.esac.esa.int/Gaia/gdr3/gaia_source/> — 3,386 gzipped CSV files, 0.75 TB
- Coverage: the whole sky, all 152 columns of `gaia_source`
- Updates: none. DR3 is a fixed release; DR4 will be a separate dataset when it lands.
- License: CC BY 4.0. Credit ESA/Gaia/DPAC.

## Tables

| Table | Rows | Description |
|---|---|---|
| `gaia_source` | 1.81 B when complete | one star: `ra`/`dec`, `parallax`, proper motion, three-band photometry, and 140 more columns of errors, correlations, quality flags and astrophysical estimates |
| `gaia_files` | one per source file | which of the 3,386 files are loaded, how many stars each held, and the md5 it was verified against |

## This is loaded a piece at a time

The full catalogue is 0.75 TB to download. Loaded, it measures 338 bytes a star — 10.85 million
stars in 3.50 GiB — so the whole thing should land near **600 GB**. It is loaded in bounded runs
rather than one sitting:

```bash
GAIA_FILES=50 ./gaia/populate/run.sh       # the next fifty files
GAIA_JOBS=16 ./gaia/populate/run.sh        # the rest, harder
./gaia/populate/run.sh                     # the rest, about two hours
```

A file is an independent 230 MB download and a single insert, so the work parallelises cleanly and
`GAIA_JOBS` decides how much of the machine and of ESA's CDN to use. Measured: eight at a time load
eight files in 15.7 s, about 2 s each against 11 s serial, pulling 117 MB/s. Eight is the default.

`gaia_files` is what makes that safe. A file is recorded only after its stars are committed, so a
run can be stopped at any point, and `06_what_is_loaded.sql` will tell you honestly what fraction
of the sky is present. Ordering follows HEALPix, so a partial load is a contiguous region of sky
rather than a random sample — worth knowing before drawing conclusions from one.

## source_id is a sky position

The top bits of `source_id` are the star's HEALPix level 12 pixel, so **ordering by `source_id` is
ordering by position on the sky**. ESA's files are split the same way, one per range of HEALPix
level 8 pixels, and named for it. That single fact does most of the design work here: the sort key
is `source_id`, a cone search reads a contiguous run rather than the table, and each file maps onto
a known interval the monitor can check.

```sql
-- everything near the Pleiades, reading a contiguous run of the table
WITH 56.75 AS ra0, 24.1167 AS dec0
SELECT source_id, ra, dec, phot_g_mean_mag
FROM gaia_source WHERE greatCircleAngle(ra0, dec0, ra, dec) < 0.1 ORDER BY phot_g_mean_mag;
```

## Nulls mean something here

102 of the 152 columns are `Nullable`, and which ones was **measured rather than assumed**: a column
is nullable if and only if a missing value actually appeared for it across three widely separated
regions of sky, 1.33 million stars.

`parallax` is one of them, and it matters most. A source with only a two-parameter astrometric
solution has no distance at all — about 15% of them — and writing zero would place that star at
infinite distance. Filter on `parallax_over_error` before turning a parallax into a distance; a
parallax that is smaller than its own uncertainty is not a measurement.

## Notes on the files

- They are **ECSV**: a thousand lines of YAML-in-comments describing every column's type, unit and
  meaning, then an ordinary CSV header and the data. The schema in this repository was generated
  from that header, so the types and the column comments are ESA's own rather than inferred.
- The preamble is exactly 1000 lines and byte-identical in every file. The loader checks that rather
  than assuming it: if ESA ever changes it, the column order being trusted here is no longer safe.
- **Missing values are the four characters `null`**, not an empty field, and booleans are written
  the way Python prints them, quotes included: `"True"` / `"False"`.
- ESA publishes an md5 for every file in `_MD5SUM.txt`. The loader verifies each download against it
  before reading a single row, and records the checksum in `gaia_files`.
- Watch the trailing slash. `…/gaia_source//GaiaSource_000000-003111.csv.gz` returns the CDN's file
  browser page with **HTTP 200** — a silently wrong answer that only the checksum catches.

## Compression

Astronomical measurements are high-entropy — a mantissa of real noise does not repeat — so a
general-purpose codec has little to work with. This table reaches about 2.5× and that is close to
the ceiling.

Most of that now comes from the server rather than from this schema. **Since 26.10 ClickHouse
defaults to ZSTD(3) for any part over roughly 100 MiB** (measured: a 20 M-row part still gets LZ4 at
1.87×, a 60 M-row part gets 2.494×, which is ZSTD(3) to the byte). Gaia's parts are far above that,
so the floats are ZSTD-compressed whether or not anything is declared here — writing an explicit
`CODEC(ZSTD(3))` on all 93 of them produced *identical* output, 179,187,115 bytes either way, so
they are not declared.

What is left is the part a general-purpose default cannot know: `T64` on the integer columns and
`Delta` on `source_id`, which is monotonic because it is the sort key. Those are worth 0.95% on top
of the default — 180,903,440 down to 179,187,115 on a test file.

For scale, against the older LZ4 default the same file was 225,571,690 bytes, and hand-written
codecs brought it to 182,368,142 — a 19% win that the server now does better by itself. If you are
reading this on a build older than 26.10, or on a part small enough to fall under the threshold,
expect LZ4 and a correspondingly larger table.

Gorilla, which is designed for floating point, was *worse* than plain ZSTD on this data — it expects
slowly-varying time series, and adjacent stars' positions are not that.
