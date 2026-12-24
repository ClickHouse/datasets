# deps.dev — every resolved dependency graph in four ecosystems, 37.7 billion rows

What a package's `package.json` asks for is a set of version ranges. What you actually install
is a graph: hundreds of exact versions, chosen by the ecosystem's resolver, most of which the
author never named. Google's [Open Source Insights](https://deps.dev/) runs that resolution for
every published version of every package it tracks and publishes the answer. This is six of its
tables, 37.7 billion rows, replaced whole every week.

- Source: `bigquery-public-data.deps_dev_v1` on BigQuery, read directly into ClickHouse through
  the BigQuery Storage Read API
- Snapshots: deps.dev takes one a week, on Mondays; we load the newest and replace everything
- Coverage: resolved graphs for **npm, Maven, PyPI and Cargo**; package-to-project links also
  for Go, NuGet and RubyGems; artefact hashes for all but Go
- Updates: weekly, Tuesdays at 05:00 UTC
- License: deps.dev's own generated data is CC BY 4.0; see [License](#license)

## What "resolved" means, and why it is 19 billion rows

`deps_dev_dependency_graph_edges` is one row per **edge of one root's graph**. Not one row per
dependency — one row per edge, repeated inside every graph that contains it. The six rows below
are part of what installing `ripgrep 13.0.0` from crates.io gets you, and `memchr 2.8.3` appears
in them twice because two different crates asked for it:

| requirement | from_name | from_version | to_name | to_version |
|---|---|---|---|---|
| `^2.4.0` | aho-corasick | 0.7.20 | memchr | 2.8.3 |
| `^0.1.6` | atty | 0.2.14 | hermit-abi | 0.1.19 |
| `^0.2` | atty | 0.2.14 | libc | 0.2.191 |
| `^0.3` | atty | 0.2.14 | winapi | 0.3.9 |
| `^1.2.0` | bstr | 0.2.17 | lazy_static | 1.5.1 |
| `^2.7.1` | bstr | 1.13.1 | memchr | 2.8.3 |

So `(system, name, version)` is the root being installed, `from_*` and `to_*` are the two ends
of the edge, and `requirement` is the range the edge satisfied. Always filter on the root first —
it is the sort key, and asking for one root reads a few hundred rows out of nineteen billion.

That repetition is the whole point. It is what lets you ask what the world would have to rebuild
if one version of one package changed, rather than what one manifest says.

## Tables

| Table | Rows | What it is |
|---|---|---|
| `deps_dev_dependency_graph_edges` | 19.1 B | **every edge of every resolved graph**, with the requirement string that chose it |
| `deps_dev_dependencies` | 8.74 B | the flattened form: a version and each version it resolves to, direct or transitive |
| `deps_dev_dependents` | 8.74 B | the same graph from the other end: a version and everything that pulls it in |
| `deps_dev_package_version_hashes` | 872 M | MD5, SHA-1, SHA-256 and SHA-512 of 218 million released artefacts |
| `deps_dev_package_version_to_project` | 219 M | which source repository a package version is believed to come from |
| `deps_dev_projects` | 5.53 M | those repositories: stars, forks, open issues, licenses, OSS-Fuzz coverage |

`minimum_depth` is 1 for a direct dependency, 2 for something a direct dependency pulled in, and
so on. It is a *minimum* because the same version is usually reachable by several paths.

## Four ecosystems, not seven

Resolution is expensive and deps.dev does not do it everywhere. The three graph tables carry npm,
Maven, PyPI and Cargo only:

| System | Dependency rows | Share |
|---|---|---|
| NPM | 7.75 B | 88.7% |
| MAVEN | 694.9 M | 7.9% |
| PYPI | 205.6 M | 2.4% |
| CARGO | 89.2 M | 1.0% |

Go, NuGet and RubyGems appear in `deps_dev_package_version_to_project` (Go is 44.2 M of its 219 M
rows, second only to npm) and, except for Go, in the hashes. If you query the graph tables for
`system = 'GO'` you get nothing — not an empty answer about Go, just a gap in the source.

npm's 88.7% is not because npm publishes nine times as much as Maven. It is because almost
nothing an npm install fetches was asked for. Of all the resolved dependencies in each
ecosystem, the share at depth 1 — the ones a manifest actually names — is:

| System | At depth 1 | Everything else |
|---|---|---|
| NPM | 6.0% | 94.0% |
| CARGO | 11.1% | 88.9% |
| MAVEN | 18.0% | 82.0% |
| PYPI | 21.7% | 78.3% |

Every one of those transitive arrivals is a row, in every graph that reaches it.

## Dependencies and dependents are the same number

Both tables hold exactly 8,744,598,585 rows, because they are one relation read from its two
ends. Both are kept because `deps_dev_dependents` carries a column its mirror does not —
`dependent_is_highest_release_with_resolution`, which tells you whether the depending version is
the newest release of that package, and so whether "X still depends on Y" means today or only
once meant.

The two compress very differently — 11.9 GiB against 54.0 GiB for the same rows — because
`deps_dev_dependencies` is sorted so that a package's resolved set lands together, and
`deps_dev_dependents` is sorted so that its dependent set does. Each pays for the other's order.

## Hashes

218,128,309 artefacts, each with all four of MD5, SHA-1, SHA-256 and SHA-512 — the table is
exactly four times the artefact count, with no gaps. `hash` is the digest in hex, upper case:
32 characters for MD5, 40 for SHA-1, 64 for SHA-256, 128 for SHA-512. The sort key starts with
`hash`, so "which package did this file come from" is a point lookup — `sha256sum` the file,
upper-case it, and ask.

BigQuery hands `BYTES` to ClickHouse as base64 *text*, not as bytes, so the loader decodes
before it hex-encodes. The first version did not, and stored 88-character hex of the base64
string: valid hex, even length, wrong, and matching nothing anyone could paste in.

## What is not loaded

Nine of the export's fifteen tables, about 385 million rows: `PackageVersions`, `Advisories`, and
the seven per-ecosystem `Requirements` tables. They are shaped as repeated records that do not
flatten into columns — `MavenRequirements` alone would become 89 scalar columns of mostly
nothing — and they want unnesting to long format first, which is a different job from this one.

What you lose with them: per-version license and publication metadata, the OSV advisory join, and
the *declared* requirement ranges as the manifest wrote them. The resolved requirement that was
actually used is here, on every edge.

## Freshness

Every row of every table carries the same `snapshot` date, and the six always agree — a load that
cannot finish leaves the old snapshot in place rather than a mixture. The monitor checks that
agreement daily, along with the row counts against BigQuery's own partition metadata.

deps.dev's snapshots are weekly and timestamped to the microsecond; ours are dates. A snapshot
taken late on a Monday is read the next morning and is usually in place by Tuesday afternoon.

## License

deps.dev's own generated data — the resolution, the graphs, the links — is published under
[CC BY 4.0](https://creativecommons.org/licenses/by/4.0/), with attribution to
[deps.dev](https://deps.dev/). Fields it aggregates from elsewhere (registry metadata, GitHub
counts, OSV, OpenSSF Scorecard) carry whatever license their own source does. Package *names*,
*versions* and *hashes* are facts about published artefacts; none of the package content itself
is here.
