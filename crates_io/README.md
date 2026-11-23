# crates.io — every line of every Rust crate

The source of all **375,356 crates** on crates.io, at the newest non-yanked version of each:
**4,055,624,929 lines** across 15,979,294 files.

| Table | Rows | Description |
|---|---|---|
| `crates_io_lines` | 4,055,624,929 | one row per line of every text file |
| `crates_io_files` | 15,979,294 | one row per file, including the ones that did not become lines |
| `crates_io_crates` | 375,356 | one row per crate, from crates.io's own database dump |

## Where it comes from

crates.io publishes a **complete database dump** at
[`static.crates.io/db-dump.tar.gz`](https://static.crates.io/db-dump.tar.gz) — 2.3 GB holding
every crate, every version, and the download counts. That is the index, so there is no
per-crate metadata request; the CDN is only ever asked for `.crate` files.

That dump is why `crates_io_crates` is the richest package table in this collection:
`downloads` is the lifetime total across all versions, and `keywords`, `categories`,
`edition`, `rust_version` and the three timestamps all come straight from it.

## What is in it

| | lines |
|---|---|
| Rust | 2.47 B |
| C | 234.7 M |
| JSON | 143.9 M |
| C++ | 118.7 M |
| Markdown | 110.7 M |

The C is not incidental. A `-sys` crate is the convention for a thin binding to a system
library, and crates that vendor and compile C through a `build.rs` are common enough to be
their own category — `03_what_rust_links_to.sql` separates them.

## The editions

| edition | crates |
|---|---|
| 2021 | 171,716 |
| 2024 | 148,353 |
| 2018 | 40,947 |
| 2015 | 140 |

An edition is Rust's way of making breaking changes without splitting the language, and
nothing forces an upgrade — so this is a clean measure of ecosystem inertia.

## Two upstream oddities the checks had to learn

Both were verified against the real `.crate` files, and both are the archive's doing rather
than the extractor's:

- **`designal-0.3.2` and `emheap-0.1.1` ship `cargo.toml`, lowercase.** Packed on a
  case-insensitive filesystem. The manifest check matches case-insensitively.
- **`egc-0.1.2` has fifteen files under ten distinct top-level directories** —
  `12652441326/egc-0.1.2/Cargo.toml`, each file under its own numeric directory, and
  `libedgegrid-0.1.1` is the same shape. There is no single wrapper to strip, so the
  extractor removes the prefix where it matches and leaves the rest alone.

26 crates of 375,356 produced no rows at all — the CDN declines a few whose owners asked for
them to be hidden.

## Which version

The newest **non-yanked** version. A yanked version stays downloadable so existing lockfiles
keep working, but `cargo add` will not choose it; a crate whose every version is yanked is
absent, and the monitor asserts that.

### On reuse

These are other people's copyrighted works, redistributed in full.
`crates_io_crates.license` carries the declared SPDX expression — crates.io requires one —
so anything built on this can filter by it.

## What a line is

`line` is what was between the terminators and nothing else — no trimming, no tab expansion,
CRLF normalised away. An empty string is a blank line, not a missing value, and `line_number`
is 1-based.

A file becomes lines if it decodes as UTF-8, holds no NUL byte, and is under 1 MiB;
everything else gets a row in `crates_io_files` with `skipped` saying which test it failed.
crates.io is tidier than most registries here, because `cargo package` includes what the
manifest names and nothing else by default.

## Weekly

Every load replaces all three tables. A run compares the dump against what is loaded — an
order-independent XOR of a hash per `(name, version)` — and stops there if they match.

## Example queries

| | |
|---|---|
| `01_unsafe_rust.sql` | how much of Rust is not safe Rust, weighted by downloads |
| `02_the_edition_migration.sql` | how fast the ecosystem moves between editions |
| `03_what_rust_links_to.sql` | the C underneath: `-sys` crates and `build.rs` |
| `04_downloads_versus_code.sql` | the crates everyone depends on, and how small they are |
| `05_macros.sql` | `macro_rules!`, proc macros, and `#[derive]` |
| `06_what_did_not_become_lines.sql` | the filter, measured |
