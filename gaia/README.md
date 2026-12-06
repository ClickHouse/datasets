# Gaia DR3 and DR4: two billion stars, and 395 billion rows of what Gaia saw of them

The position, motion, distance and colour of **two billion stars**, measured by ESA's Gaia
spacecraft. It is the catalogue modern astronomy measures the Milky Way against: before Gaia, good
parallaxes existed for a few thousand stars; Gaia has them for more than a billion.

Two releases, each in tables of its own:

- **DR3** (2022, 34 months of observations): `gaia_source`, 1.81 billion stars, 152 columns.
- **DR4** (2 December 2026, 66 months, 2014-07-25 to 2020-01-20): every product of ESA's bulk
  download, one `dr4_*` table each - 142 tables, **395 billion rows**, 82 TB of Parquet. Besides
  `dr4_gaia_source` (2.00 billion sources) it carries what DR3 never published: every individual
  transit of every star (`dr4_epoch_photometry`, 122 billion rows), the on-board detections
  (`dr4_onboard_detection_af_xp`, 155 billion), spectra, binary orbits, variability, quasars,
  galaxies, asteroids, exoplanet candidates and the dormant black holes.

- Source: <https://cdn.gea.esac.esa.int/Gaia/gdr3/gaia_source/> (DR3, 3,386 gzipped CSV files,
  0.75 TB) and <https://cdn.gea.esac.esa.int/Gaia/gdr4/> (DR4, 498,263 Parquet files, 82 TB)
- Updates: none. Both are fixed releases. DR5 is due no earlier than the end of 2030, and will get
  tables of its own the same way.
- License: **CC BY-NC 3.0 IGO** (<https://www.cosmos.esa.int/web/gaia-users/license>), which covers
  all Gaia data. Credit ESA/Gaia/DPAC and cite as <https://www.cosmos.esa.int/web/gaia-users/credits>
  asks. Commercial use is governed by ESA's archive terms, not by this repository.

## Tables

| Table | Rows | Description |
|---|---|---|
| `gaia_source` | 1.81 B when complete | DR3. One star: `ra`/`dec`, `parallax`, proper motion, three-band photometry, and 140 more columns of errors, correlations, quality flags and astrophysical estimates |
| `gaia_files` | one per source file | DR3: which of the 3,386 files are loaded, how many stars each held, and the md5 it was verified against |
| `dr4_*` | 395 B in all | DR4: one table per ESA product, named as ESA names it (`dr4_gaia_source`, `dr4_epoch_photometry`, `dr4_vari_summary`, ...); the full list, with row counts and sort keys, is [dr4/products.tsv](dr4/products.tsv) |
| `dr4_files` | one per DR4 file | which of the 498,263 DR4 files are loaded, into which table, with the rows and md5 each was checked against |

## Gaia DR4

ESA publishes DR4 as VOParquet: ordinary Parquet whose footer also carries the IVOA VOTable that
describes every column. Every one of the 142 products in the public repository is here, with ESA's
own column descriptions and units as column comments. What is not here is what ESA does not put
in the public repository: the full versions of six epoch products (`epoch_astrometry`,
`epoch_image`, `epoch_photometry_ccd`, `rvs_epoch_spectrum`, `xp_epoch_crowding`,
`xp_epoch_spectrum`, about 470 TB together), which ESA serves only over SFTP on request. Their
bright-star subsets, the six `dr4_*_golden_sample` tables (33 TB, G < 16 mag, or G_RVS < 14 for the
RVS spectra), are here.

```bash
lib/run.sh gaia dr4                                   # all of it, resuming where it stopped
GAIA_DR4_TABLES=dr4_vari_agn lib/run.sh gaia dr4      # one table
GAIA_DR4_JOBS=6 lib/run.sh gaia dr4                   # harder (default 4)
```

The load order is `dr4_gaia_source` first, then the products from the smallest up, so the many
small catalogue tables are complete within hours and the multi-terabyte ones (the spectra, the
epoch photometry, the golden samples) arrive last. `06_what_is_loaded.sql` says which tables are
complete.

**The schemas are generated, from the files.** [dr4/tools/generate.py](dr4/tools/generate.py)
writes `dr4_*.sql` from two passes that read only Parquet footers (range requests, no data):
[survey.py](dr4/tools/survey.py) takes each product's column types and its VOTable, and
[prepass.py](dr4/tools/prepass.py) reads the footer of all 498,263 files for their row counts and
the number of nulls in every column. A column is `Nullable` if and only if a null occurs in it
somewhere in the release - not in a sample. ESA declares nearly every column optional; in fact
2,700 of 4,500 are never null, and they are plain types here.

The loader then holds the files to that. It reads with `input_format_null_as_default = 0`, because
ClickHouse's default writes a zero for a null arriving in a non-`Nullable` column - measured on
`vari_agn`, six missing structure-function scatters read back as `0.0` - and a zero parallax is a
star at infinity. A file whose columns are not exactly the table's is refused too
(`input_format_parquet_allow_missing_columns = 0`, and a footer check for extra ones), and every
file's md5 is checked against the product's `_MD5SUM.txt` before a row of it is read.

**Sort keys.** Every table with a `source_id` is ordered by it (plus `transit_id` where there is
one), so a DR4 table is laid out on the sky exactly like DR3's `gaia_source` and a join between two
of them on `source_id` reads both in order. The 25 products without a `source_id` - on-board
detections, scan law, crowded-field images, extinction maps - are keyed by hand in `generate.py`.

**Every column is ZSTD(3).** On a GaiaSource file it is 252 MiB against LZ4's 315 MiB and the
Parquet's 239 MiB, and on epoch photometry 226 MiB against 297 MiB; at 82 TB that is the difference
between storing roughly what ESA ships and storing a quarter more.

### How a batch is made safe to stop

A unit of work is a batch of consecutive files of one product, up to 3 GB, loaded by **one insert
straight into the target table**. Not through a staging table: on this disk `MOVE PARTITION`
copies every file of every part while holding the disk's metadata lock, and doing that for every
batch of 82 TB would hold the lock for most of a week. Instead each insert is named, and that name
is written down before it runs:

1. the batch writes an *intent* - its query id, files, md5s and row counts (from the footers, so
   known before a row is sent) - to `.state/gaia/dr4/intent/`;
2. it inserts under that query id, compares `query_log`'s `written_rows` with the footers, and
   writes one `dr4_files` row per file;
3. it deletes the intent.

A run killed anywhere leaves its intents behind, and the next run settles them before planning:
an insert that `query_log` says finished with exactly the expected rows gets the ledger it never
wrote; anything else has its parts dropped by name from `part_log`. The one thing that cannot be
undone that way is a part already merged into another, and then the table is moved to
`.state/gaia/dr4/broken/` and skipped rather than loaded on top of; the monitor's ledger check will
also be red for it. Repair is to delete the batch's files' rows (they are a contiguous `source_id`
range) and remove the marker.

The monitor reconciles every `dr4_*` table against its ledger, and every fully loaded table against
the row count ESA's footers give.

Both paths were tested by killing the whole load mid-insert: once before any part was committed
(settle found nothing to drop), and once after, with the inserts still running on the server after
their clients had died - settle killed them, dropped their parts, and the table again equalled its
ledger to the row.

### Parts under a gigabyte

Inserted blocks are capped at 768 MiB uncompressed (`GAIA_DR4_BLOCK_BYTES`), because the writer
stores a part under 1 GiB as a single packed object and anything over it as a file per column.
At 2 GiB blocks one 2.9 GB batch of `gaia_source` became 8 parts and **3,299 S3 PUTs**, nearly all of
the insert's time spent waiting on them; at 768 MiB the same batch is 10 packed parts and 20 PUTs.
The squashing overshoots its target by up to one input block, which is why the cap is not 1 GiB
itself: a 1 GiB target produced 1.17 GiB parts, every one of them over the line.

Measured with the writer shared with a dozen other loads (load average 80 on 32 cores): about 70 s
to insert a 2.9 GB batch, of which the server spent most waiting for a CPU, not for S3 or the CDN -
downloading the same batch takes 5 s and checking it 6.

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
