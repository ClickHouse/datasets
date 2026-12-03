# PyPI — every line of every Python source distribution

The source of all **1,015,807 PyPI projects that ship source**, one row per line, at the
version `pip install` would give you today.

It is the largest fetch of the package-source corpora — 821 GiB of archives — and the one
whose contents vary most, because an sdist is whatever its author decided to put in it.

## Tables

| Table | Rows | Description |
|---|---|---|
| `pypi_lines` | billions | one row per line of every text file |
| `pypi_files` | tens of millions | one row per file, including the ones that did not become lines |
| `pypi_projects` | 1,015,807 | one row per project, from PyPI's own metadata |

## Which projects

Only those with a **source distribution**. PyPI has over 947,000 project *names* in its simple
index; 1,015,807 have ever published an sdist. The rest are wheels-only.

That distinction matters more than it sounds. A wheel is a *built* artefact: for a pure-Python
project it happens to contain the same `.py` files, but for anything with an extension module
it contains compiled objects and no source at all. A project with no sdist has no source to
read, so it is absent rather than represented by something that is not what its author wrote.

## Which version

The one `pip install <name>` resolves to, which means **PEP 440 ordering** — not semver, and
not a tuple of integers:

| | |
|---|---|
| `1.10` is above `1.9` | numeric, not lexicographic |
| `2.0rc1` is below `2.0` | a pre-release sorts before its own release |
| `1.0.post1` is above `1.0` | a post-release sorts after |
| `1.0.dev1` is below `1.0rc1` | dev, then pre, then final, then post |
| `1!1.0` is above `99.0` | an epoch overrides everything |

**Pre-releases are excluded** unless a project has nothing else, because `pip install foo` will
not hand you `2.0rc1` while `1.9` exists. A project whose only releases are pre-releases — and
there are plenty of abandoned ones — still gets its newest.

A few thousand versions predate PEP 440 and `packaging` refuses to parse them. Those projects
are not dropped; they fall back to the most recently uploaded release.

## Where the index comes from

**BigQuery**, not pypi.org. PyPI publishes
[`bigquery-public-data.pypi.distribution_metadata`](https://console.cloud.google.com/bigquery?p=bigquery-public-data&d=pypi):
one row per distribution file, 26.4 million of them, 175.8 GiB. The alternative is one request
per project to the simple API — a million requests a run against a nonprofit's CDN, to learn
something that is already published in bulk.

Only the small columns are read, so the query scans about 2 GiB and costs about a cent.
(`description` alone is most of that 175.8 GiB, being every project's README.)

It takes half an hour, almost all of it paging 10.2 million rows out of the BigQuery API.
`bq extract` would be far quicker and cannot be used: it needs a destination table, and the
service account holds `bigquery.jobUser` and nothing else, deliberately — see
`docs/bigquery-credentials.md`.

**The project names are cross-checked against [pypi.org/simple/](https://pypi.org/simple/)**,
one request, 46 MB. The BigQuery table is a mirror and a mirror can go stale; comparing the two
is how a load finds out, rather than quietly shipping last month's PyPI.

## Rate and schedule

`PYPI_JOBS=10`, **and it must not be raised.** Ten is where
[bandersnatch](https://github.com/pypa/bandersnatch) — PyPI's own mirroring client — caps its
workers, which makes it the number the Warehouse maintainers have blessed for bulk reads. The
whole fetch is about seventeen hours at that rate.

**Monthly**, `0 2 3 * *`, not weekly. Every load replaces all three tables, which means
re-fetching 821 GiB; weekly would be three and a half terabytes a month out of a CDN that
Fastly donates to the PSF. PyPI's shape does not change much in four weeks.

A run begins by comparing the index against what is loaded — an order-independent XOR of a hash
per `(name, version)`, one number against one number. If they match the run ends there. Only
projects that were actually read count towards the live side, so a load that died half way does
not fingerprint as complete.

### On reuse

These are other people's copyrighted works, redistributed in full. `pypi_projects.license`
records the declared string unmodified, and it is **a mess by nature**: PyPI's metadata lets
that field be an SPDX identifier, a license name, or the entire text of the license pasted in.
It is truncated at 200 characters. The license on a package governs its code here exactly as it
does on PyPI.

## What a line is

`line` is what was between the terminators and nothing else — no trimming, no tab expansion,
CRLF normalised away. An empty string is a blank line in the file, not a missing value, and
`line_number` is 1-based so it matches what an editor shows.

A file becomes lines if it decodes as UTF-8, holds no NUL byte, and is under 1 MiB. Everything
else gets a row in `pypi_files` with `skipped` saying which test it failed:

| `skipped` | Meaning |
|---|---|
| *(empty)* | read; its lines are in `pypi_lines` |
| `binary` | contains a NUL — bundled wheels, compiled objects, images, model weights |
| `too_large` | over 1 MiB, which on PyPI means generated bindings or shipped data |
| `not_utf8` | text, but in an encoding a `String` column cannot hold without lying |

PyPI is the collection's best argument for keeping that inventory. The mean sdist is **847 KB
against a median of 12 KB**: a minority of projects ship their training data, their reference
corpora or a vendored C library inside the source archive, and `06_what_did_not_become_lines.sql`
is how to see that rather than guess at it.

## Sort order

`pypi_lines` is sorted by `(name, path, line_number)` — PyPI in file order. A project reads one
contiguous range, a file a smaller one, and adjacent lines of the same module compress the way
you would hope.

There is no inverted index on `line`. At this size a text query is a scan of one
well-compressed column, which is seconds rather than milliseconds, and an index over billions
of lines of source would cost more to keep than it saves.

## Example queries

| | |
|---|---|
| `01_most_imported_modules.sql` | the real standard library, by what a million packages import |
| `02_packaging_migration.sql` | setup.py → setup.cfg → pyproject.toml, as a census |
| `03_type_annotations.sql` | how much of Python is typed now |
| `04_what_pypi_is_written_in.sql` | the C, Fortran and Rust under the Python |
| `05_python2_holdouts.sql` | what is left of Python 2, six years after it ended |
| `06_what_did_not_become_lines.sql` | the filter, measured |
