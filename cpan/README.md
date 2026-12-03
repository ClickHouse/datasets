# CPAN — every line of every Perl distribution

The source of all **44,619 distributions** currently indexed on CPAN, one row per line: the
modules, their POD, their tests — and CPAN's test culture means the tests are a large share of
it — the `Makefile.PL` and `Build.PL` that decide how each installs, and the `Changes` files
that record what happened.

Thirty-odd years of one language's public library, which is a long enough run that the archive
has its own archaeology in it.

## Tables

| Table | Rows | Description |
|---|---|---|
| `cpan_lines` | ~217 million | one row per line of every text file |
| `cpan_files` | ~1.4 million | one row per file, including those that did not become lines |
| `cpan_distributions` | 44,619 | one row per distribution, from the module index |

## Distributions, not modules

The index is keyed the other way round — a line per *module*, each naming the archive it came
from — and `Dist::Zilla` is one distribution containing dozens of modules. Collapsing by archive
gives the distributions, and `modules` keeps the names the index attributed to each, which is how
you find a distribution when all you know is a module name.

`author` is the PAUSE id, taken from the archive's path. CPAN stores everything under
`authors/id/<letter>/<two letters>/<PAUSE id>/`, so the uploader is part of the address of every
file — the one durable piece of provenance the network has.

## Current CPAN, not BackPAN

The index names **one archive per module**: the newest its author uploaded. So this is what
`cpan` would install today, with no superseded releases. BackPAN keeps every version ever
published and is several times larger; if it is wanted it is a second dataset.

44,437 of the 44,619 archives parse into a clean `(distribution, version)` pair. The other 182
keep the whole filename as the distribution and an empty version — kept rather than guessed at
or dropped.

## Not all tar

CPAN is the one archive in this collection that is not uniformly tar: **44,049 `.tar.gz`, 381
`.tgz`, 180 `.zip`, nine `.tar.bz2`**. The tars stream straight out of the HTTP response; a zip
cannot, because its index is at the end of the file and reading one means seeking, so those 180
are read into memory first. All of them are loaded.

## Where it comes from

[`modules/02packages.details.txt.gz`](https://cpan.metacpan.org/modules/02packages.details.txt.gz)
— the file every CPAN client reads — and an archive per distribution under `authors/id/`.

**We fetch from `cpan.metacpan.org`**, a CDN-backed mirror the MetaCPAN project runs for
automated clients. The volunteer mirrors listed at cpan.org are not for pulling the whole network
through, and `www.cpan.org` redirects to one of them. Six parallel streams, once a week.

### On reuse

These are other people's copyrighted works, redistributed in full. Perl distributions are
conventionally licensed under the same terms as Perl itself — Artistic or GPL — but the license
is declared in each distribution's metadata rather than in the index, so unlike CRAN there is no
`license` column here. The `META.json` and `META.yml` of every distribution are in
`cpan_lines`, which is where that information lives.

## What a line is

`line` is what was between the terminators: no trimming, no tab expansion, CRLF normalised away,
1-based numbering. A file becomes lines if it decodes as UTF-8, holds no NUL byte, and is under
1 MiB; everything else gets a row in `cpan_files` with `skipped` saying which test it failed —
`binary`, `too_large`, `not_utf8`. CPAN is old enough that `not_utf8` is a real category rather
than a curiosity.

## How it is kept up to date

Weekly, `10 4 * * 3`. A run begins by fetching the index and comparing it against what is
loaded — an order-independent XOR of a hash per `(distribution, version)` — and ends there if
they match.

The load then validates itself **against the index rather than against its own output**: every
distribution the index listed must have produced rows, and the swap is refused if too many did
not. Two tables written by the same pass will always agree with each other, including when both
are wrong.

## Example queries

| | |
|---|---|
| `01_grep_all_of_cpan.sql` | every surviving two-argument `open`, with its line |
| `02_what_cpan_is_made_of.sql` | lines by language, and how much of Perl is prose |
| `03_the_test_culture.sql` | the share of each distribution that is tests |
| `04_the_prolific.sql` | the people who wrote CPAN |
| `05_where_perl_drops_into_c.sql` | XS, and the ratio of C to Perl in a binding |
| `06_what_did_not_become_lines.sql` | the filter, measured |
