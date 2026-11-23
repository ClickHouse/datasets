# Gentoo — the whole portage tree

Every build recipe in Gentoo: **19,474 packages** across 174 categories, **33,601 ebuilds**,
**4,609,698 lines**.

| Table | Rows | Description |
|---|---|---|
| `gentoo_packages` | 19,474 | one row per package, with maintainers from `metadata.xml` |
| `gentoo_ebuilds` | 33,601 | one row per package *version*, with its architecture keywords |
| `gentoo_files` | 133,609 | one row per file in the tree |
| `gentoo_lines` | 4,609,698 | one row per line |

## A recipe corpus, not a source corpus

An ebuild says where upstream's tarball lives and how to build it. **The code it builds is not
here** — look in `debian`, `pypi`, `cran` or `crates_io` for that.

## What Gentoo has that nothing else does

**Per-architecture keywords.** Gentoo compiles everything from source and is maintained for
fourteen architectures at once, marking every package *version* on each as stable (tested),
testing (`~arch` — builds, but has not been through stabilisation), or not supported.

The result splits in two, and the split is policy rather than decay:

| | stable | testing-only |
|---|---|---|
| amd64 | 15,103 | 10,415 |
| x86 | 11,743 | 9,276 |
| arm64 | 7,775 | 7,047 |
| **riscv** | **0** | **12,030** |
| **sparc** | **0** | **8,611** |
| **m68k** | **0** | **2,613** |

Six architectures carry stable keywords. The rest — alpha, hppa, loong, m68k, mips, riscv,
s390, sparc — carry none at all, because there is not the hardware or the manpower to run
stabilisation on them. A `pct_stabilised` of 0 does not mean broken; it means nobody is
promising. 2,613 ebuilds are still keyworded for the Motorola 68000.

**Maintainership stated out loud.** Every one of the 19,474 packages has a `metadata.xml`, and
2,170 of them name nobody. Over a tenth of the distribution is unowned, and Gentoo records
that in the repository rather than leaving it to be inferred from inactivity.

## Where it comes from

One file: [`distfiles.gentoo.org/snapshots/gentoo-latest.tar.xz`](https://distfiles.gentoo.org/snapshots/gentoo-latest.tar.xz),
50 MB compressed, 248 MB out, 133,609 files.

Gentoo publishes that snapshot daily *precisely so that readers do not have to rsync the
tree*, so **this dataset never touches the rsync mirrors**. One HTTP request a day against the
distfiles CDN is both the polite form and the fast one.

## Everything parsed out of an ebuild is best effort

An ebuild is **bash**, not a data format. The flat `NAME="value"` assignments at the top are
reliable — the package manager sources the file and reads the variables back, so the format
requires them to be there — but nothing here executes bash, so a value assembled in a
function, interpolated from `${PV}`, or set by an inherited eclass is not resolved.

What that looks like in practice:

| field | empty | why |
|---|---|---|
| `eapi` | 0% | mandatory, and never set by an eclass — the one complete field |
| `description` | 1.6% | |
| `inherit` | 7.5% | an ebuild that needs no eclass |
| `slot` | 12.9% | the eclass sets it — `acct-user`, `perl-module` and friends |
| `homepage` | 18.1% | likewise |
| `keywords` | 23.6% | **correct**: a live `-9999` ebuild has no keywords by convention |
| `iuse` | 56.9% | most packages have no optional features |

Empty means *"not stated flatly in this file"*, not *"absent"*. `eapi` is the field to count
on, which is why the monitor asserts it is never empty and nothing else is.

## Languages

`language` names `Ebuild` and `Eclass` apart from `Shell` even though all three are bash,
because telling them apart is most of what this corpus is for: an ebuild is one package's
recipe, an eclass is the shared logic several thousand of them inherit. Changing
`toolchain-funcs` touches a seventh of the tree.

## Daily

`50 6 * * *`. Every load replaces all four tables, and refuses to swap if the snapshot yields
fewer than 18,000 packages.

### On reuse

The ebuilds are Gentoo's own, GPL-2.0. `gentoo_packages.licenses` records the licence of the
*upstream software each package builds*, which is a different thing.

## Example queries

| | |
|---|---|
| `01_the_architecture_census.sql` | which hardware the free software world still builds for |
| `02_eclasses.sql` | the shared build logic, and the blast radius of each piece |
| `03_use_flags.sql` | the vocabulary of optional features |
| `04_who_maintains_gentoo.sql` | who carries the tree, and how much of it has nobody |
| `05_eapi_modernisation.sql` | which corners nobody has been through lately |
| `06_what_an_ebuild_does.sql` | the phase functions, and the `\|\| die` idiom |
