# RubyGems — every line of every gem

The source of all **198,049 gems** on RubyGems, at the newest live version of each:
**1,049,372,278 lines** across 9.55 million files.

| Table | Rows | Description |
|---|---|---|
| `rubygems_lines` | 1,049,372,278 | one row per line of every text file |
| `rubygems_files` | 9,545,914 | one row per file, including the ones that did not become lines |
| `rubygems_gems` | 198,049 | one row per gem, from the compact index |

## The index is an append-only log, not a snapshot

[`index.rubygems.org/versions`](https://index.rubygems.org/versions) is 24.7 MB and the
single most important thing to understand before trusting any number here. It opens with one
line per gem listing every version that existed when it was last rebuilt, and **every
publication since has appended another line** — `rails` appears on three of them. A version
written with a leading `-` is a yank, recorded the same way: as an addition saying the
version went away.

So the current state is the accumulation, not the last line. Reading it as a snapshot gets
the wrong version for every gem published since the file was last rebuilt, which is most of
the interesting ones.

`total_versions` and `yanked_versions` come out of that accumulation. 55 gems have had every
version yanked and are absent entirely — nothing of them is installable today, and the
monitor asserts they are not here.

## A gem is a tar of three files

Not an archive of source. The outer tar holds `metadata.gz`, `data.tar.gz` and
`checksums.yaml.gz`, and the code is inside the second — the only nested archive in this
collection.

The inner tar has **no wrapping directory**: a gem unpacks flat, with `lib/foo.rb` at the
top. Nothing is stripped from its paths, which is unlike every other corpus here.

Six gems contain a directory named after themselves anyway, and that is the archive's doing
rather than the extractor's. `genie-0.1` is the specimen: it ships `genie-0.1.gem` **and**
`trimurti-0.1.gem` as files, plus unpacked copies of both. Somebody packaged their gems
inside a gem.

## About 1% of RubyGems is empty

**1,939 of 198,049 gems have no files at all** — their `data.tar.gz` contains zero members.
Squatted names and abandoned first publishes. 25 of 25 sampled were fetched and opened to
confirm it, so this is a property of the registry and not a gap in the dataset.

That matters for the load's safety check, which would otherwise read a registry that is 1%
empty by nature as a short load. The fetcher records every gem it downloaded cleanly and
found nothing in, and the loader refuses to swap only on gems it **neither read nor saw
empty** — 4 of them on the run that produced this dataset.

## The shape of the registry

| | gems | share of lines |
|---|---|---|
| empty | 1,939 | 0% |
| under 100 lines | 15,667 | 0.06% |
| 100–500 | 76,728 | 2.05% |
| 500–2,000 | 64,187 | 6.10% |
| 2,000–20,000 | 33,602 | 18.75% |
| over 20,000 | 5,926 | **73.04%** |

Three per cent of the gems hold three quarters of the code.

## What is in it

| | lines |
|---|---|
| Ruby | 426.7 M |
| JavaScript | 103.3 M |
| JSON | 57.5 M |
| C | 53.0 M |
| YAML | 38.5 M |

The JavaScript is mostly the asset pipeline — gems that vendor a front-end library so Rails
can serve it. The C is native extensions: **4,539 gems** carry one, built at install time by
an `extconf.rb`, which is why installing some gems needs a compiler.

## Platform builds are not here

The index spells them `1.16.0-x86_64-linux` and they carry precompiled binaries for one
architecture. The plain version of the same gem is the one with the Ruby in it, and that is
what this takes.

### On reuse

These are other people's copyrighted works, redistributed in full.

## What a line is

`line` is what was between the terminators and nothing else — no trimming, no tab expansion,
CRLF normalised away. An empty string is a blank line, not a missing value, and `line_number`
is 1-based.

A file becomes lines if it decodes as UTF-8, holds no NUL byte, and is under 1 MiB;
everything else gets a row in `rubygems_files` with `skipped` saying which test it failed.

## Weekly

`30 5 * * 5`. Every load replaces all three tables, because gems are yanked and appending
would keep code RubyGems no longer offers.

## Example queries

| | |
|---|---|
| `01_metaprogramming.sql` | `method_missing`, `define_method`, and reopening core classes |
| `02_native_extensions.sql` | the gems that are not really Ruby |
| `03_the_tiny_gem_problem.sql` | 3% of gems hold 73% of the code |
| `04_what_gems_require.sql` | what Ruby reaches for |
| `05_testing_frameworks.sql` | RSpec against Minitest, across the whole registry |
| `06_what_did_not_become_lines.sql` | the filter, measured |
