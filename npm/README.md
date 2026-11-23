# npm — every line of every package

The largest corpus in this collection: **4,602,823 packages**, at the newest release of each.

| Table | Rows | Description |
|---|---|---|
| `npm_lines` | tens of billions | one row per line of every text file |
| `npm_files` | hundreds of millions | one row per file, including the ones that did not become lines |
| `npm_packages` | 4,602,823 | one row per package |

## Two sources, and no crawling

Most registries in this collection need one request per package just to find out what to
download. npm needs none.

**The index is one BigQuery query.** [deps.dev](https://deps.dev) publishes a weekly snapshot
of every package version it knows about, with its own version ordering in
`VersionInfo.Ordinal` — so neither the package list nor semver precedence has to be obtained
from npm.

**The tarball URL is derivable** from the name and version, including for scoped packages,
where the scope stays in the path and is dropped from the filename:

```
express@4.21.2      -> registry.npmjs.org/express/-/express-4.21.2.tgz
@types/node@20.0.0  -> registry.npmjs.org/@types/node/-/node-20.0.0.tgz
```

So the registry is only ever asked for tarballs.

### The filter that is load-bearing

**deps.dev stores synthetic dependency-graph nodes in the same `Name` column as real
packages**, spelled like `@-xun/symbiote>3.2.0>mdast-util-tight-comments>micromark-util-symbol`:

| | |
|---|---|
| real names (no `>`) | **4,602,823** |
| synthetic graph nodes | 8,769,838 |

Without `NOT CONTAINS_SUBSTR(Name, '>')` this would spend days fetching names that have never
existed and record each as "not downloadable" — a silently partial dataset rather than a
failure. The count is cross-checked against `replicate.npmjs.com`'s own `total_rows`
(4,638,875 on 2026-11-23, 0.8% apart) and the load stops if they drift more than a tenth.

## Which version

**The highest release, not the `latest` dist-tag.** Those are usually the same and
occasionally are not: a maintainer can point `latest` at an older version with
`npm dist-tag`, and `npm install` would then give you that. Resolving the tag properly means
4.6 million registry requests to learn something that differs for a fraction of a percent.

Prereleases are excluded unless a package has nothing else.

## npm ships build output, not source

This is the thing that makes npm different from every other corpus here. CRAN, Debian, CPAN
and PyPI distribute what the author wrote. npm distributes whatever `npm publish` was told to
include, and for a large share of the registry that is the **output** of a build: a webpack
or esbuild bundle, JavaScript transpiled from TypeScript that is not itself shipped, `.d.ts`
files generated from it.

`01_what_npm_actually_ships.sql` measures that rather than assuming it, including a
shape-based test for minification — **a file whose mean line is over 500 characters has had
its newlines taken out**, whatever it is called.

That matters for `npm_lines` specifically: a minified bundle is one line of a hundred
thousand characters, and there are a great many of them. **Filter on `npm_files.language` and
on line length before drawing any conclusion about how JavaScript is written.**

## No yanking

`npm unpublish` is restricted to the first 72 hours and to packages nothing depends on, so
almost everything ever published is still installable. The only way to retire a package is to
**deprecate** it, which leaves the code in place and attaches a message. That message is in
`npm_packages.deprecated`, and it is a small corpus of its own — see `05_deprecation.sql`.

## Rate and schedule

`NPM_JOBS=12`. registry.npmjs.org is a commercial CDN built for every CI job in the world,
which is a different kind of host from hackage.haskell.org or a university mirror — but
twelve is still where this stays without a reason to go further.

**Monthly**, `0 1 10 * *`. Every load replaces all three tables.

The BigQuery export is split into 16 buckets on a hash of the name, because `bq query` holds
every row in memory before emitting any — measured at 5.8 GB of RSS and an empty output file
38 minutes into PyPI's unbucketed 10-million-row export. Finished buckets are kept, so a
rerun resumes.

### On reuse

These are other people's copyrighted works, redistributed in full.
`npm_packages.license` records the declared string unmodified, from deps.dev.

## What a line is

`line` is what was between the terminators and nothing else — no trimming, no tab expansion,
CRLF normalised away. An empty string is a blank line, not a missing value, and `line_number`
is 1-based.

A file becomes lines if it decodes as UTF-8, holds no NUL byte, and is under 1 MiB.
Everything else gets a row in `npm_files` with `skipped` saying which test it failed.

Every npm tarball wraps its contents in a directory called `package/`, whatever the package
is named; that wrapper is stripped, so `index.js` is `index.js`.

## Example queries

| | |
|---|---|
| `01_what_npm_actually_ships.sql` | how much of npm is build output rather than source |
| `02_the_scope_economy.sql` | who owns the namespaces |
| `03_most_required_modules.sql` | what JavaScript reaches for, CommonJS and ESM together |
| `04_the_tiny_package_problem.sql` | how much of npm is smaller than `left-pad` |
| `05_deprecation.sql` | what maintainers say when they give up |
| `06_the_age_of_the_registry.sql` | when npm's current code was last touched |
