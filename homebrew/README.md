# Homebrew — 16,588 build recipes, and how often each was installed

Every formula and cask in Homebrew's two main taps, with their Ruby source, their dependency
graph, and **Homebrew's published install counts**.

| Table | Rows | Description |
|---|---|---|
| `homebrew_formulae` | 8,741 | one row per formula in homebrew/core, with install counts |
| `homebrew_casks` | 7,847 | one row per cask in homebrew/cask: macOS applications |
| `homebrew_analytics` | 308,586 | every published count: 5 categories × 30/90/365 days |
| `homebrew_files` | 16,925 | one row per file in either tap |
| `homebrew_lines` | 909,691 | one row per line of the recipes |

## This is a recipe corpus, not a source corpus

A formula is a Ruby file saying where an upstream tarball lives, what it depends on, and how
to build it on macOS. **The code it builds is not here** — that belongs to somebody else and
lives in `debian`, `pypi`, `cran` and the rest of the collection.

What makes Homebrew worth having anyway is that it publishes its telemetry. No other package
manager in this collection tells you how often anything was installed.

## The analytics

Homebrew collects anonymous, opt-out usage data and publishes **all of it**, which is why this
dataset can answer questions the others cannot.

The most useful distinction it draws is between an install and a *requested* install:

| | installs, 365 d | asked for by name |
|---|---|---|
| `ca-certificates` | 5,385,532 | 158,214 |
| `gh` | 3,181,145 | 3,174,034 |

`gh` is a destination: essentially everyone who has it, typed its name. `ca-certificates` is
infrastructure: it is on millions of machines and almost nobody asked for it. The ratio
between the two columns is what a package *is*, and `01_dependency_or_destination.sql` sorts
the whole archive by it.

Three things to know before trusting the numbers:

- **The windows overlap.** 30d, 90d and 365d are three separate published series, not buckets.
  Do not add them.
- **They are computed independently and disagree at the margin.** `curl-impersonate` reported
  7,999 installs over 30 days and 7,996 over 365; 32 formulae are "requested" one or two times
  more often than they were installed. The monitor bounds these rather than forbidding them.
- **The item key in `homebrew_analytics` is the formula _as invoked_.** `python@3.12` and
  `python@3.12 --HEAD` are separate rows in Homebrew's published data. The per-formula columns
  in `homebrew_formulae` roll those together by taking the part before the first space;
  `homebrew_analytics` keeps them apart, as published.

`homebrew_analytics` also carries two categories with no per-formula column: `build_error`,
the source builds that failed, and `os_versions`, which macOS releases the installs came from.

## Where it comes from, and how the two sources check each other

Five files, 51 MB in total, so the whole load takes seconds:

| | |
|---|---|
| [`formulae.brew.sh/api/formula.json`](https://formulae.brew.sh/api/formula.json) | 8,741 formulae, full metadata |
| [`formulae.brew.sh/api/cask.json`](https://formulae.brew.sh/api/cask.json) | 7,847 casks |
| `formulae.brew.sh/api/analytics/{category}/{window}.json` | 15 files |
| `codeload.github.com/Homebrew/homebrew-core` | the Ruby, 9 MB |
| `codeload.github.com/Homebrew/homebrew-cask` | the Ruby, 2 MB |

The JSON API and the tap tarball are two independent renderings of the same repository, built
minutes apart. **That is the validation**: a formula the API lists whose file is absent from
the tarball is normal in ones and twos — `archgw` was the one on 2026-11-23 — and a sign of a
stale mirror in the dozens. Checking a load against a second source beats checking it against
its own output, which always agrees with itself.

`ruby_source_path` joins `homebrew_formulae` to `homebrew_files` and `homebrew_lines` exactly.

## A trap worth naming

The published counts are **strings with thousands separators** — `"7,665,480"`. Fed straight
into a `UInt64` column they become zero, and the dataset still looks structurally fine: right
row counts, right names, every install silently nil. The monitor asserts that the largest
365-day count exceeds a million for exactly this reason.

## Daily

`40 6 * * *`. The analytics move every day and the whole dataset costs 51 MB, which is less
than a single package in most of the other corpora. Every load replaces all five tables.

`homebrew_analytics` is a **snapshot, not a history** — Homebrew publishes the trailing window,
not the days inside it. `start_date` and `end_date` record which window each row came from.

### On reuse

The recipes are Homebrew's own, under its BSD-2-Clause licence; `homebrew_formulae.license`
records the licence of the *upstream software each formula builds*, which is a different thing
and is not a claim about the recipe.

## Example queries

| | |
|---|---|
| `01_dependency_or_destination.sql` | what people want, versus what they merely end up with |
| `02_what_breaks_when_built.sql` | the formulae that fail when there is no bottle |
| `03_the_dependency_graph.sql` | what the rest of Homebrew is built on |
| `04_how_a_recipe_is_written.sql` | the DSL vocabulary: autotools, cmake, cargo, and `patch` |
| `05_who_ships_mac_software.sql` | who publishes the Mac desktop, by install count |
| `06_the_long_tail.sql` | 100 formulae are half the traffic; 5,741 are 0.6% of it |
