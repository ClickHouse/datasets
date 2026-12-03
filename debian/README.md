# Debian — every line of the source of an operating system

The complete source of Debian unstable — **43,892 source package versions**, 42,365 distinct
packages — one row per line: **6,261,193,611 lines** across 28 million files. 702 GiB of text,
39.6 GiB on disk — the C, C++, Rust, Go, Java, Python, Perl and shell that a general-purpose
operating system is actually assembled from, at the versions Debian ships, with Debian's own
packaging beside each one.

**135.5 GB of tarballs**, of which 128.6 GB is upstream source exactly as its authors released
it, 4.3 GB extra upstream components, and 1.9 GB of Debian's own work.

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

## On reuse

These are other people's copyrighted works redistributed in full. Everything in `main` is
DFSG-free by Debian's own definition and policy requires `debian/copyright` to record the license
of every file — that file is itself in this dataset, at `archive = 'debian'`, `path =
'debian/copyright'`. `contrib` and `non-free` are not free, and `component` is how you exclude
them.

## How it is kept up to date

Weekly, `40 1 * * 2`, from `deb.debian.org` — the CDN in front of the mirror network, which
serves the world's apt. Six parallel streams; pointing this at one of the volunteer mirrors
instead would not be polite, and the loader says so.

A run begins by fetching the four `Sources` indexes and comparing them against what is loaded —
an order-independent XOR of a hash per `(package, version)`, one number against one number. If
they match, the run ends there. Only packages whose sources were actually read count on the live
side, so a load that died half way does not fingerprint as complete.

**Every load replaces all three tables.** Packages leave unstable, and appending would keep
source Debian no longer ships.

## Example queries

| | |
|---|---|
| `01_what_an_operating_system_is_written_in.sql` | languages by line, upstream and Debian separately |
| `02_the_distribution_patch_queue.sql` | everything Debian changes about what it ships |
| `03_grep_the_whole_distribution.sql` | every surviving call to `gets()` in the archive |
| `04_who_maintains_debian.sql` | maintainers by packages and by lines |
| `05_how_much_of_debian_is_debian.sql` | the ratio of packaging to upstream, per package |
| `06_what_did_not_become_lines.sql` | the filter, measured |
