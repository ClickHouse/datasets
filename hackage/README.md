# Hackage — every line of every Haskell package

The source of all **19,737 packages** on Hackage, one row per line: about **87 million lines**
across 563,218 files. Not a sample — every package `cabal install` could install this
morning, at the version it would pick.

It is the smallest of the package-source corpora by a wide margin: Hackage is 2 GB of tarballs
where Debian is three quarters of a terabyte. It is also the most self-describing, because a
Haskell package has to declare everything it needs before it will build.

## Tables

| Table | Rows | Description |
|---|---|---|
| `hackage_lines` | 86,861,666 | one row per line of every text file |
| `hackage_files` | 563,218 | one row per file, including the ones that did not become lines |
| `hackage_packages` | 19,737 | one row per package, from Hackage's own index |

## Where it comes from

Hackage publishes [`01-index.tar.gz`](https://hackage.haskell.org/01-index.tar.gz) — the index
`cabal` itself reads — and a source tarball per release at a URL made entirely out of the name
and the version. 141 MB for the index, 2 GB for everything it points at.

**Not `packages/index.tar.gz`.** That is the legacy form of the same index, and it is a trap:
it carries one `.cabal` per release where `01-index` carries the whole revision history,
202,935 files against 155,949. Read the legacy one and every package appears to be on its first
revision, which is wrong for 31,705 of them.

Six parallel streams against hackage.haskell.org, once a week. The whole fetch is under ten
minutes at that rate, so there is nothing to be gained by going harder at a volunteer-run
service.

## Which version

The newest **preferred** version of each package.

Hackage has no yanking. What it has is `preferred-versions`: a file per package holding a Cabal
version range, which the maintainer narrows to steer installers away from a release that turned
out to be broken. 1,437 packages have one. The version chosen here is the newest version that
range does *not* exclude, and `deprecated_versions` counts the ones it does.

Twelve packages have had **every** version deprecated. Those are not dropped — the tarballs are
still served and the code is still real — but `version_deprecated` marks them, so a query that
wants only healthy packages can say so.

Separately, 1,343 packages are deprecated at the package level, listed in
[`deprecated.json`](https://hackage.haskell.org/packages/deprecated.json) with a pointer to a
replacement where there is one. That is the `deprecated` and `in_favour_of` pair, and it is
recorded rather than applied for the same reason.

### Version ordering

Haskell's PVP makes this easy: a version is a sequence of integers separated by dots and
nothing else, verified across all 155,949 of them, so versions compare as a tuple of integers.
No pre-release suffixes, no build metadata, none of the semver tie-breaking that crates.io and
RubyGems need.

## Metadata revisions

A thing Hackage does that no other registry here does: a maintainer can **edit the `.cabal` of
an already-published release** without republishing it. The tarball is immutable; the declared
dependency bounds are not.

It exists because a library that declared `< 1.5` keeps refusing to build against 1.5 forever,
long after 1.5 turned out to be fine, and somebody has to go back and say so. So `revisions`
counts how many times the metadata of the version carried here has been rewritten since it was
uploaded — up to 41 times, for `avers-0.0.17.1`, whose source has not changed in years. It is a
decent proxy for how much of the ecosystem depends on you.

The metadata columns (`synopsis`, `license`, `author`, `maintainer`, `category`, `homepage`)
come from the newest revision, which is the one `cabal` would act on.

## What was removed

Hackage almost never deletes a release, and what it does delete is spam — packages named after
game cheats, uploaded to get a link indexed, taken down by the admins. The index is append-only
so it still lists them; their tarballs answer `410 Gone`. Those are the `not downloadable`
problems in a load's log, and there are a handful.

One package is broken on Hackage's own side: `hermes-1.3.4.3` answers 500 with
`openBinaryFile: does not exist` from its blob store, and will until someone there fixes it.
A permanently broken release is recorded as a problem and skipped rather than failing the load
— the guard against a source that has started refusing *everything* is the count of index
entries that produced no rows, checked against the index before the tables are swapped.

### On reuse

These are other people's copyrighted works, redistributed in full.
`hackage_packages.license` records the declared string for each, unmodified. Note that it is
**not** normalised: Cabal moved from its own licence names to SPDX identifiers in 2017 and
nothing rewrote the packages already published, so `BSD3` and `BSD-3-Clause` are both present
and mean the same thing. `06_licences.sql` shows the grouping. The licence on a package governs
its code here exactly as it does on Hackage.

## What a line is

`line` is what was between the terminators and nothing else — no trimming, no tab expansion,
CRLF normalised away. An empty string is a blank line in the file, not a missing value, and
`line_number` is 1-based so it matches what an editor shows.

A file becomes lines if it decodes as UTF-8, holds no NUL byte, and is under 1 MiB. Everything
else gets a row in `hackage_files` with `skipped` saying which test it failed:

| `skipped` | Meaning |
|---|---|
| *(empty)* | read; its lines are in `hackage_lines` |
| `binary` | contains a NUL — test fixtures, images, compiled artefacts |
| `too_large` | over 1 MiB, which on Hackage usually means a generated parser or an embedded table |
| `not_utf8` | text, but in an encoding a `String` column cannot hold without lying |

## Languages

`language` separates the Haskell family rather than lumping it together:

- `.hs` is Haskell, and `.hs-boot` is too — a hand-written interface that exists only to break
  a module import cycle.
- `.hsc` and `.chs` are Haskell with C bindings woven in, expanded by `hsc2hs` and `c2hs`
  before the compiler sees them. Both read as Haskell.
- `.lhs` is **Literate Haskell**, listed apart on purpose: it is a document with the code
  indented inside it, so most of its lines are prose and counting them as Haskell would
  overstate the language.
- `.cabal` is its own thing, the declaration that makes a directory a package.

There is a lot of C here, and it is not incidental: a large share of Hackage is bindings to
something written in C.

## Sort order

`hackage_lines` is sorted by `(name, path, line_number)` — Hackage in file order. A package
reads one contiguous range, a file a smaller one, and adjacent lines of the same module
compress the way you would hope. At this size every text query is a scan and a scan takes
about a second.

## How it is kept up to date

Weekly, `20 5 * * 6`. A run begins by fetching the index and comparing it against what is
loaded — an order-independent XOR of a hash per `(name, version)`, so one number against one
number. If they match the run ends there, having downloaded 141 MB. Only packages that were
actually read count towards the live side of that comparison, so a load that died half way does
not fingerprint as complete.

**Every load replaces all three tables**, and the replacement is refused if more than fifty of
the index's releases produced no rows. That bound is tight where the other registries' are in
the hundreds, because Hackage has no routine yanking for it to absorb.

## Example queries

| | |
|---|---|
| `01_language_extensions.sql` | which GHC extensions Haskell actually runs on |
| `02_most_imported_modules.sql` | the real standard library, by what gets imported |
| `03_operators.sql` | the homemade punctuation, and who coined it |
| `04_escaping_purity.sql` | `unsafePerformIO` and friends: where the type system gets overruled |
| `05_cabal_revisions.sql` | the releases whose bounds were renegotiated most |
| `06_licences.sql` | licences, and the half-finished migration to SPDX |

## Two bugs this dataset found in the shared extractor

Both were in `lib/package-lines.py`'s `Wrapper`, which decides whether an archive wraps itself
in a `<name>-<version>/` directory and strips it if so. Both left the wrapper on every path of
the archives they hit, and both were found here and fixed for every corpus:

1. **A leading `./`.** `tar c .` writes members as `./Dist-1.00/lib/Foo.pm`. The `./` is not a
   directory but it looks like one, so it was stripped *instead of* the real wrapper. 192 CPAN
   distributions came out that way, including `xmltv` and `jQuery`.
2. **An AppleDouble first member.** An archive rolled up on a Mac can begin with
   `./._Dist-1.00`, a 244-byte resource fork for the directory itself. It has no slash, so the
   wrapper logic concluded "this archive is flat" and stripped nothing at all. Hackage's
   `BirdPP-1.1` is the only one here; all ten of its paths kept their prefix.

The monitor asserts the absence of both, which is how they surfaced.
