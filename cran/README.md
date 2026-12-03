# CRAN — every line of every R package

The source of all 25,834 packages currently on CRAN, one row per line: about **300 million
lines** across 1.9 million files. Not a sample, not the popular ones — everything `install.packages()`
could install this morning.

It is the first of a set. The same shape is going to npm, PyPI, crates.io and the rest; CRAN is
first because it is the one that fits in an afternoon, at 19.7 GB, and it proves the machinery.

## Tables

| Table | Rows | Description |
|---|---|---|
| `cran_lines` | ~300 million | one row per line of every text file |
| `cran_files` | ~1.9 million | one row per file, including the ones that did not become lines |
| `cran_packages` | 25,834 | one row per package, from CRAN's own index |

## Where it comes from

CRAN publishes [`src/contrib/PACKAGES`](https://cloud.r-project.org/src/contrib/PACKAGES) — the
index R's own installer reads — and a source tarball per package beside it. There is no bulk
archive and no API, so having all of CRAN means fetching all of CRAN.

**We fetch from [cloud.r-project.org](https://cloud.r-project.org/), not cran.r-project.org.**
The first is Posit's CDN mirror, which exists because every `install.packages()` in the world
hits it. The second is the master that the official mirrors rsync from, run by the R Foundation,
and pulling 19.7 GB through it would be taking from a volunteer service what a CDN is standing
right there to give. Six parallel streams, once a week.

### On reuse

These are other people's copyrighted works, redistributed in full. Every package on CRAN carries
a license — CRAN will not accept one that does not — and `cran_packages.license` records the
declared string for each, unmodified, so anything built on this can filter by it. The licenses
are overwhelmingly GPL, MIT and Apache, but "overwhelmingly" is not "entirely", and the license
on a package governs its code here exactly as it does on CRAN.

## Current versions only

CRAN keeps every superseded release under `src/contrib/Archive/`. This is not that: one row per
package, the version CRAN offers today, with `published` saying when it went up. The archive is
several times larger and almost entirely lines that are already here; if it is wanted it is a
second dataset, not a flag on this one.

## What a line is

`line` is what was between the terminators and nothing else — no trimming, no tab expansion,
CRLF normalised away. An empty string is a blank line in the file, not a missing value, and
`line_number` is 1-based so it matches what an editor shows.

A file becomes lines if it decodes as UTF-8, holds no NUL byte, and is under 1 MiB. Everything
else gets a row in `cran_files` with `skipped` saying which test it failed:

| `skipped` | Meaning |
|---|---|
| *(empty)* | read; its lines are in `cran_lines` |
| `binary` | contains a NUL — `.rda` data, shared objects, images, PDFs |
| `too_large` | over 1 MiB, which on CRAN means a generated parser or an embedded table |
| `not_utf8` | text, but in an encoding a `String` column cannot hold without lying |

That table is the point of having an inventory at all. Every corpus of source code is filtered,
and usually the filter is invisible; here you can measure it. By file count the skipped share is
small, by bytes it is most of CRAN, because binaries are large and source lines are not.

## Sort order

`cran_lines` is sorted by `(package, path, line_number)` — CRAN in file order. A package reads
one contiguous range, a file reads a smaller one, and adjacent lines of the same program
compress the way you would hope.

There is no inverted index on `line`, deliberately. Three hundred million lines is a scan, and
at this size a scan of one well-compressed column takes seconds. That stops being true at
npm's twenty-seven billion, and that is a problem for the npm dataset to solve.

## How it is kept up to date

Weekly, `20 3 * * 1`. CRAN publishes a hundred or so new versions a day against twenty-six
thousand packages, so a daily run would re-fetch 19.7 GB to move a third of a percent of the
rows.

A run begins by fetching the index and comparing it against what is loaded — an order-independent
XOR of a hash per `(package, version)`, so one number against one number. If they match the run
ends there, having downloaded one file. Only packages that were actually read count towards the
live side of that comparison, so a load that died half way does not fingerprint as complete.

**Every load replaces all three tables.** Packages leave CRAN — archived for a failing check,
withdrawn by their author — and appending would keep code CRAN no longer offers.

## Example queries

| | |
|---|---|
| `01_grep_all_of_cran.sql` | every use of `eval(parse(text=))` in every package, with its line |
| `02_what_r_packages_are_made_of.sql` | lines by language, and how little of CRAN is R |
| `03_the_biggest_packages.sql` | the largest packages, and what they are large with |
| `04_licenses.sql` | licenses weighted by line as well as by package |
| `05_what_cran_depends_on.sql` | the packages the rest of CRAN is built on |
| `06_what_did_not_become_lines.sql` | the filter, measured |
