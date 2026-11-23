# Arch Linux — the official repositories and the AUR

| Table | Rows | Description |
|---|---|---|
| `arch_packages` | 15,782 | every binary package in core, extra and multilib |
| `arch_aur` | 126,002 | every package in the Arch User Repository |

## This one has no recipe text, and that is a measured decision

`gentoo` and `homebrew` carry the full text of their build recipes. **Arch does not, because
Arch publishes no bulk source for PKGBUILDs.** The only route is one request per package:

- **126,002** for the AUR. Asking a volunteer-run service for that, to collect recipes, is not
  a reasonable thing to do.
- **12,580** for the official repositories, against the Arch team's self-hosted GitLab. This
  looked proportionate and is not: four concurrent workers were answered with **HTTP 429
  within about three minutes** on 2026-11-23, and the limit was still in force twenty seconds
  after the run stopped.

So `gitlab.archlinux.org` is left alone. **The default load makes four requests in total** —
three package databases from the mirror CDN and one bulk export from the AUR — and burdens
nobody.

`ARCH_PKGBUILDS=1` makes `build.py` collect the official recipes anyway, serially, `ARCH_DELAY`
seconds apart (default 1.0, about three and a half hours for one pass). Nothing loads them yet:
there are no `arch_files` / `arch_lines` tables, because a defined-but-empty table is its own
problem. The `state` repo carries a commit hash per pkgbase, which is what would make an
incremental version cheap enough to run weekly. That is the follow-up.

## `votes` and `popularity` are not the same question

The AUR publishes both, and the gap between them is the most useful thing in this dataset.

- **`votes`** is cumulative since the package was submitted and **never decays**. It rewards
  age: a package from 2012 with 2,000 votes may have none of them from this decade.
- **`popularity`** is a decaying score over recent votes and installs. It rewards being used
  *now*.

Sorting by the ratio separates a monument from a live package — see
`01_votes_versus_popularity.sql`.

## What the AUR is actually for

| flavour | packages | mean votes | orphaned |
|---|---|---|---|
| plain | 74,772 | 4.4 | 8,701 |
| `-git` (upstream HEAD) | 30,766 | 3.0 | 4,476 |
| `-bin` (vendor binary, not compiled) | 15,508 | 2.9 | 1,019 |
| version-pinned | 4,375 | 3.9 | 702 |

A quarter of the AUR tracks upstream's git HEAD and another eighth repackages a vendor binary
without compiling anything. So it is less "software Arch forgot" than "versions Arch would not
ship".

## The orphanage

**14,968 of 126,002 packages have no maintainer**, and 9,755 are flagged out of date by a
user. The two overlap without being the same thing: an orphan may still build perfectly, and
a maintained package can sit flagged for years.

| state | packages | mean days since touched |
|---|---|---|
| maintained and not flagged | 106,264 | 748 |
| orphaned | 9,983 | 1,371 |
| orphaned **and** flagged | 4,985 | **2,251** |
| flagged out of date | 4,770 | 1,412 |

## Where it comes from

| | requests |
|---|---|
| `geo.mirror.pkgbuild.com/{core,extra,multilib}/os/x86_64/<repo>.db` | 3 |
| `aur.archlinux.org/packages-meta-ext-v1.json.gz` (15 MB) | 1 |

A `.db` is a tar of `<pkg>-<ver>/desc` files in pacman's own `%FIELD%` block format, parsed by
hand. The numeric fields are the ones that would fail silently if that parser drifted — row
counts and names would stay perfect while every size went to zero — so the monitor asserts
they are populated.

## `base` is the unit to group on

`gcc`, `gcc-libs` and `gcc-fortran` are three rows with one `base`. The pkgbase is the source
package a set of binaries is built from, and the thing Arch's packaging repositories are
organised by: 12,546 pkgbases produce 15,782 binaries.

## Daily

`20 7 * * *`. Arch is a rolling release with no point versions, so there is no release to wait
for; every load replaces both tables.

## Example queries

| | |
|---|---|
| `01_votes_versus_popularity.sql` | monuments versus packages people still run |
| `02_the_orphanage.sql` | what nobody is looking after |
| `03_what_arch_is_made_of.sql` | by installed size, with the compression ratio |
| `04_the_rolling_release.sql` | how fast Arch actually churns |
| `05_official_versus_aur.sql` | `-git`, `-bin`, and what the AUR is for |
| `06_the_dependency_graph.sql` | runtime versus build-only dependents |
