# Debian — every line of the source of an operating system

The complete source of Debian unstable — **43,892 source package versions**, 42,365 distinct
packages — one row per line: **6,261,193,611 lines** across 28 million files. 702 GiB of text,
39.6 GiB on disk — the C, C++, Rust, Go, Java, Python, Perl and shell that a general-purpose
operating system is actually assembled from, at the versions Debian ships, with Debian's own
packaging beside each one.

**135.5 GB of tarballs**, of which 128.6 GB is upstream source exactly as its authors released
it, 4.3 GB extra upstream components, and 1.9 GB of Debian's own work.

Beside unstable, the same three tables hold **every stable release**, 1.1 buzz (1996) to 13 trixie
(2025), with a `release` column, so a file, a package or a language can be followed across thirty
years - see [The stable releases](#the-stable-releases).

## Debian's archive really does contain the source

This is worth saying because it is the thing that makes the dataset possible. Debian's `pool/`
holds the upstream tarball itself — `foo_1.2.3.orig.tar.xz` is the file the upstream project
released, byte for byte — not a URL pointing at one. That is why `apt-get source` works against
a plain mirror with no network access to upstream, and it is what separates Debian from Gentoo
and Arch, whose repositories hold only build recipes and fetch the source from upstream at build
time.

It also means Debian is not a duplicate of the language registries. Most of it is C and C++ that
was never on PyPI or npm; where it does overlap, it is the version Debian chose rather than the
latest; and the `.debian.tar.xz` carries a patch queue that exists nowhere else.

## Tables

| Table | Rows | Description |
|---|---|---|
| `debian_lines` | 6,261,193,611 | one row per line of every text file |
| `debian_files` | 28,003,395 | one row per file, including those that did not become lines |
| `debian_packages` | 43,892 | one row per source package **version**, from the `Sources` index |
| `debian_release_lines` | 26,474,026,719 | the same as `debian_lines`, for each of the eighteen stable releases |
| `debian_release_files` | 107,393,691 | the same as `debian_files`, per release |
| `debian_release_packages` | 257,788 | the same as `debian_packages`, with `release`, `release_version`, `release_date` |

Source packages, not binary ones. `src:gcc-15` is one row and produces a hundred and forty
`.deb`s; `binary` lists their names. A binary package has no source in it — the source package
is where the code is.

## `archive` — the column that makes this Debian

A source package is two or three tarballs, and they are not the same kind of thing:

| `archive` | What it is |
|---|---|
| `upstream` | the `.orig.tar.*` — the upstream project's own release, untouched |
| `upstream-<name>` | an `.orig-<name>.tar.*`, an extra upstream component vendored alongside |
| `debian` | the `.debian.tar.xz` — Debian's packaging, which is only ever `debian/` |
| `native` | a native package's single tarball, `debian/` included |
| `diff` | a format `1.0` `.diff.gz`, stored as the one text file it is |

So `WHERE archive = 'debian'` is every distribution patch, changelog and build rule in Debian and
nothing else, and `WHERE archive = 'upstream'` is the software as its authors shipped it. The
paths are the ones you would see after `dpkg-source -x`: the upstream tree with `debian/` laid on
top, and extra components in a directory named after them.

Formats, which determine which of those a package has: 42,371 `3.0 (quilt)`, 840 `3.0 (native)`,
161 old `1.0`.

## Unstable, not stable

Sid is the only suite that has everything — stable is a frozen subset and testing is sid minus
whatever is currently broken. `component` keeps `main` apart from `contrib`, `non-free` and
`non-free-firmware`, which matters: main is DFSG-free by definition and the others are not.

### A source package can be in sid at several versions at once

**The key is `(package, version)`, not `package`.** The index lists every source version still
needed by a binary present in the suite — a transition half finished, an old library whose
reverse dependencies have not been rebuilt — so on the day this was written **1,527 of 42,365
source packages were there two or three times over**: `acl` at `2.3.2-2`, `2.3.2-3` and `2.4.0-1`
together.

That is not history creeping in. Those are all versions sid currently offers, and dropping any of
them would be discarding source Debian ships today. It does mean a query for one package should
usually say which version it means, and that anything joining `debian_packages` to
`debian_files` must join on both columns — joining on the name alone double-counts, which is how
the first load's rollup came to claim 12.96 billion lines against an actual 6.26 billion.

`debian_lines` and `debian_files` are sorted by `(package, archive, path…)` without the version,
so the two or three versions of those 1,527 packages interleave. Rows are unaffected; only
locality is, for 3.6% of packages.

## What a line is

`line` is what was between the terminators: no trimming, no tab expansion, CRLF normalised away,
1-based numbering. A file becomes lines if it decodes as UTF-8, holds no NUL byte, and is under
1 MiB; everything else gets a row in `debian_files` with `skipped` saying which test it failed —
`binary`, `too_large`, `not_utf8`.

Debian is where that inventory earns its place. The largest source package in the archive is 3.3 GB
of TeX fonts; others are game assets, sample datasets, firmware and pre-rendered documentation.
By file count the skipped share looks modest; by bytes it is most of the archive.

### A tarball may hold the same path more than once

tar permits it and 189 source packages do it — `spooles` has `doc/proto.tex` fourteen times, and
one path somewhere appears forty-four times. Every copy is kept, with its own lines numbered from
1, because the archive is what it is; extracting to disk would silently leave you only the last
one. 1,759 paths of 28 million files are affected. If you want the on-disk result, `LIMIT 1 BY
package, version, archive, path` on `debian_files` gives it.

## The stable releases

`debian_release_lines`, `debian_release_files` and `debian_release_packages` have the columns of
the sid tables with `release` in front: it is the partition and the start of the key. The package
table also has `release_version` ('1.1' ... '6.0', then '7' ... '13') and `release_date`, the day
x.0 came out. Sort by the date; the versions do not sort.

- **Each release as it was left**: its last point release, or the current point release of
  bookworm and trixie. Not the security archive, -updates or backports.
- **From archive.debian.org**, at four streams, for the archived releases; deb.debian.org for the
  supported ones. Which host has a release is asked each run, so a release that moves to the
  archive is followed there.
- **All components** each release had, as for sid.

As loaded on 2026-12-07 and topped up on 2026-12-11: 257,788 source package versions, 26.5 billion lines, 594 GiB of
tarballs, 191 GiB on disk. trixie alone is 4.3 billion lines, 150 times buzz.

| Release | Date | Source packages | Lines | Tarballs |
|---|---|---:|---:|---:|
| 1.1 buzz | 1996-06-17 | 416 | 28,814,776 | 234.65 MiB |
| 1.2 rex | 1996-12-12 | 599 | 38,155,117 | 321.15 MiB |
| 1.3 bo | 1997-06-05 | 890 | 56,677,664 | 524.57 MiB |
| 2.0 hamm | 1998-07-24 | 1,376 | 88,206,457 | 911.29 MiB |
| 2.1 slink | 1999-03-09 | 1,882 | 127,318,396 | 1.38 GiB |
| 2.2 potato | 2000-08-15 | 2,964 | 164,679,316 | 1.99 GiB |
| 3.0 woody | 2002-07-19 | 5,585 | 336,001,708 | 4.49 GiB |
| 3.1 sarge | 2005-06-06 | 9,050 | 594,116,809 | 9.12 GiB |
| 4.0 etch | 2007-04-08 | 10,552 | 776,059,697 | 12.96 GiB |
| 5.0 lenny | 2009-02-14 | 12,518 | 987,592,774 | 18.73 GiB |
| 6.0 squeeze | 2011-02-06 | 14,953 | 1,322,729,127 | 26.89 GiB |
| 7 wheezy | 2013-05-04 | 17,575 | 1,992,446,615 | 38.89 GiB |
| 8 jessie | 2015-04-25 | 21,007 | 2,310,310,198 | 48.01 GiB |
| 9 stretch | 2017-06-17 | 25,263 | 2,623,379,943 | 61.65 GiB |
| 10 buster | 2019-07-06 | 28,939 | 3,194,629,632 | 72.59 GiB |
| 11 bullseye | 2021-08-14 | 31,355 | 3,555,309,172 | 86.62 GiB |
| 12 bookworm | 2023-06-10 | 34,777 | 3,955,818,405 | 100.60 GiB |
| 13 trixie | 2025-08-09 | 38,087 | 4,321,780,913 | 107.85 GiB |

**Before hamm (1998) there is no `Sources` index.** buzz, rex and bo keep their source packages as
files under `dists/<release>/<component>/source/<section>/`, and their index is rebuilt from the
archive's directory listings:

- a `.dsc` becomes the record a `Sources` index would have had. bo has 783 of them, rex 335 and
  buzz 5;
- the files no `.dsc` accounts for are the older form, a tarball and a `.diff.gz` with nothing
  describing them. rex names them `<name>_<version>.tar.gz`. buzz names them
  `<name>-<version>.tar.gz`, which is split at the first `-<digit>` after which the name is one
  buzz's binary index knows. These packages have only a name, a version and their files.

The tarball of such a package is `archive = 'native'` - whether it is the upstream release or the
Debian tree, the archive does not say - and its `.diff.gz` is `archive = 'diff'`, as for format
1.0. A few tarballs the old indexes list are gone from the archive - bo's maelstrom, and 67 of
potato's packages (tetex-bin, perl-5.005, festvox voices and more), whose files answer 404 on
archive.debian.org. Those packages have `files = 0`; they are the only ones.

**Some 1990s tarballs are not gzip.** nslint, pcal, satan, xbl, pstotext, libtsp, ines and
libopenusb (hamm to buster) ship `compress` (`.Z`, LZW) data under a `.orig.tar.gz` name, with the
index's MD5. GNU gzip reads both, which is why nobody noticed; they are decompressed with it here.

**Packages read as nothing are retried.** A connection reset while reading a tarball loses that
package, not the run. An unchanged release is not reloaded, but every run refetches the
packages of each release that have no rows and adds what they yield - on 2026-12-11 that
recovered 30.5 million lines in 38 packages (iceweasel, gtkmm2.4, ldns, celery, paraview, ...).

One source package version appears once per release: buzz lists `ddd 1.4d-2` in both main and
contrib, and it is loaded from main.

**How it is loaded.** Release by release, oldest first, each with its own staging tables and an
index pinned while they exist. Within a release the work is cut into chunks of about 400 MB of
tarballs. Each chunk goes into a small table of its own, is counted against what the fetch wrote,
and is then moved into the release's staging table with one `MOVE PARTITION`. A run that dies
mid-chunk loses only that chunk's table. A run that dies between moving a chunk's lines and its
files is told apart by the row counts against the chunk markers, and finishes the chunk without
loading anything twice. Each release goes live as soon as it is loaded.
`lib/run.sh debian releases` runs them alone; `DEB_RELEASES_ONLY="hamm slink"` limits it to some.

## On reuse

These are other people's copyrighted works redistributed in full. Everything in `main` is
DFSG-free by Debian's own definition and policy requires `debian/copyright` to record the license
of every file — that file is itself in this dataset, at `archive = 'debian'`, `path =
'debian/copyright'`. `contrib` and `non-free` are not free, and `component` is how you exclude
them.

## How it is kept up to date

Monthly, on the 1st (`40 1 1 * *`), from `deb.debian.org` — the CDN in front of the mirror network, which
serves the world's apt. Six parallel streams; pointing this at one of the volunteer mirrors
instead would not be polite, and the loader says so.

A run begins by fetching the four `Sources` indexes and comparing them against what is loaded —
an order-independent XOR of a hash per `(package, version)`, one number against one number. If
they match, the run ends there. Only packages whose sources were actually read count on the live
side, so a load that died half way does not fingerprint as complete.

**Every load replaces all three tables.** Packages leave unstable, and appending would keep
source Debian no longer ships.

The stable releases come after sid in the same run. An archived release costs an index download
and a matching fingerprint; bookworm and trixie are reloaded after a point release, their
partitions only.

## Example queries

| | |
|---|---|
| `01_what_an_operating_system_is_written_in.sql` | languages by line, upstream and Debian separately |
| `02_the_distribution_patch_queue.sql` | everything Debian changes about what it ships |
| `03_grep_the_whole_distribution.sql` | every surviving call to `gets()` in the archive |
| `04_who_maintains_debian.sql` | maintainers by packages and by lines |
| `05_how_much_of_debian_is_debian.sql` | the ratio of packaging to upstream, per package |
| `06_what_did_not_become_lines.sql` | the filter, measured |

Queries 07 to 11 are about the stable releases.

| | |
|---|---|
| `07_thirty_years_of_debian_source.sql` | source packages, tarballs, files and lines per release |
| `08_languages_across_releases.sql` | C, C++, Python, Java, JavaScript, Perl, Rust and Go by share of lines |
| `09_the_life_of_ls_c.sql` | GNU `ls` through fileutils and coreutils, with a hash of its text |
| `10_source_formats_by_release.sql` | format 1.0, 3.0 (quilt) and 3.0 (native), release by release |
| `11_the_kernel_over_thirty_years.sql` | the biggest kernel source package of each release, by lines |
