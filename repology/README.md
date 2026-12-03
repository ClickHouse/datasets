# Repology — every package in 670 repositories, and which of them are out of date

The same software, packaged by Debian and FreeBSD and Arch and Homebrew and nixpkgs and a
hundred others, lined up side by side so the versions can be compared. 5.1 million packages,
2.3 million projects, and nine years of the history of how each one moved — 111 million rows
in 1.35 GiB, which is small enough to be surprising for what it answers.

- Source: [dumps.repology.org](https://dumps.repology.org/) — Repology's own PostgreSQL
  database, dumped whole every morning
- Coverage: **670 repositories**, every major Linux distribution and BSD, the language
  package indexes (PyPI, CPAN, crates.io, RubyGems, CRAN, Hackage), Homebrew, MacPorts,
  Chocolatey, winget, F-Droid, Nix, Guix, Spack, vcpkg
- History: each history table starts when Repology started keeping it — **2017** for the
  repository counters and the global statistics, 2018 for the project event stream, 2020 for
  the version timelines, 2022 for the release calendar
- Updates: daily, 06:30 UTC, replacing every table
- License: see [License](#license) below — Repology's code is GPLv3, its data carries no
  license statement, and the dumps are published for anyone to apply

## What Repology is for

A distribution ships `nginx 1.24.0`. Is that current? The only way to know is to look at what
everybody else ships, and the obstacle is that nobody agrees on names: Firefox is `firefox` in
Debian, `firefox` and `firefox-esr` and `firefox-bin` in Gentoo, `MozillaFirefox` in openSUSE,
`www/firefox` in FreeBSD ports. Repology's answer is a hand-written ruleset — some twenty
thousand rules — that merges and splits package names until one *project* name means one piece
of upstream software. Everything else here follows from that.

So the central join is `repology_packages.project`. Group by it and you are comparing the same
software across distributions; group by `repo` and you are measuring a distribution.

## Tables

| Table | Rows | What it is |
|---|---|---|
| `repology_packages` | 5.1 M | **one package as one repository publishes it** — version, maintainers, license, summary, CPE, links |
| `repology_projects` | 2.3 M | one row per distinct piece of software, with how many repositories carry it |
| `repology_repositories` | 670 | every repository tracked, with every counter Repology keeps |
| `repology_maintainers` | 341 k | who maintains what, keyed by the address the repository names |
| `repology_links` | 12.3 M | **every URL in any package's metadata, and whether it still answers** |
| `repology_problems` | 796 k | what Repology thinks is wrong with a package — mostly dead homepages |
| `repology_project_releases` | 24.9 M | **when each version of each project appeared and stopped being shipped** |
| `repology_repo_versions` | 29.4 M | **what version of what each repository carried, between which dates** |
| `repology_project_events` | 26.7 M | the event stream: appeared, changed version, gained or lost a repository, died |
| `repology_version_events` | 2.3 M | the release calendar — a new version of something, with how widely it spread |
| `repology_repository_history` | 6.6 M | each repository's counters, sampled every update since 2017 |
| `repology_statistics_history` | 98 k | the totals, including how much of the free-software web answers over IPv6 |
| `repology_project_cpe` | 4 k | the hand-made map from a project to its CVE naming-scheme identity |
| `repology_vulnerable_cpes` | 177 k | the version ranges the CVE catalogue calls vulnerable |
| `repology_snapshot` | — | the loader's ledger: which dump each table came from |

## The denominator problem

`repology_repositories` has twenty counters per repository and it is easy to pick the wrong
pair. Ranking distributions by `num_projects_newest / num_projects` rewards a repository for
carrying software nobody else has, because every such project is automatically `unique` and
counts in the denominator while never being able to count in the numerator.

The honest ratio is `num_projects_newest / num_projects_comparable`. `comparable` is the count
of projects whose version could be compared against somebody else's at all — it leaves out the
unique ones, the rolling ones tracked from a git branch, and the ones with no version scheme.
The same applies to `status` in `repology_packages`: the comparable statuses are `newest`,
`devel`, `outdated` and `legacy`, and the other six were never in the running.

## Repositories, families, and why Debian does not get twelve votes

A `family` is a group of repositories that share an archive: all the Debian and Ubuntu and
Devuan and Raspbian releases are `debuntu`, all the Arch derivatives `arch`. Repology counts
families, not repositories, whenever it is deciding whether a version is the newest one —
otherwise a distribution with twelve supported releases would outvote everybody else twelve to
one just by existing.

`repology_projects.num_families` is therefore the number to rank projects by, and
`repology_packages.family` the column to count distinct when you are asking how widely
something is packaged.

## Shadow repositories

A shadow repository does not make a project *exist* — a project found only in shadow
repositories is not counted as packaged — but it is still compared, which is exactly what lets
the dataset say that a distribution's Python library is four releases behind PyPI.

They are the language indexes, and they dominate the name space without dominating the row
count. 27% of `repology_packages` is shadow (1.39 M rows: 626 k from PyPI, 379 k from
crates.io, 195 k from RubyGems, 88 k from the two CPAN sources), but 1.13 M of the 1.57 M
projects that have any package at all exist *only* in shadow repositories — 72% of them, names
no operating system has ever packaged.

`WHERE NOT shadow` is the filter for "software someone actually packaged for an operating
system". `type = 'repository'` in `repology_repositories` is the same idea from the other side;
`modules` is a language index and `site` a news source.

## Versions

Three version columns, and they are not interchangeable:

- `version` — the upstream version, with the packaging epoch and revision stripped. Compare
  with this one.
- `origversion` — what the repository actually published: `1:1.24.0-2ubuntu7`. Quote this one.
- `rawversion` — what the parser read before normalisation. For debugging the parser.

Version comparison is the part that is harder than it looks, and Repology does it with
[libversion](https://github.com/repology/libversion): `1.0.10` is after `1.0.9`, `1.0rc1` is
before `1.0`, `2026a` is a version, and `1.0.0` and `1.0` are the same. The `status` column is
the result of that comparison and is the thing to trust; redoing it in SQL will not go well.

## Link rot, measured

`repology_links` is the most unusual thing here. Repology extracts every URL out of every
package's metadata — homepages, download URLs, issue trackers, git repositories, build logs —
and re-checks them on a schedule, separately over IPv4 and IPv6. Twelve million URLs, with the
date of the last success and the last failure and the length of the current failure streak.

Two traps, and a query that ignores either is wrong by millions of rows. The checker **samples**:
`ipv4_status = -2` means *out of sample*, not *failed*, and it is 7.0 M of the 12.3 M rows.
And it tries **IPv6 first**, writing `-3` into `ipv4_status` when that succeeded and IPv4 was
never attempted — 2.7 M rows, so `ipv4_status = 200` finds 1.6 M live links and misses more
than it finds. The effective status is `if(ipv4_status = -3, ipv6_status, ipv4_status)`; the
full code list is in the comment on the table.

With both filters right: 89% of the checked links answer, 4% are 404 and gone for good, 4% is
some other 4xx (mostly a forge rate-limiting the checker, not rot), and the last 2.5% is the
slow death — DNS entries gone, hosts that stopped listening, certificates nobody renewed.

## Maintainer addresses

`repology_maintainers` is keyed by an email address, because that is the only maintainer
identifier distributions have in common: Debian's `Maintainer:` field, FreeBSD's `MAINTAINER=`,
an RPM changelog, a PKGBUILD comment. These are work addresses that every one of those projects
publishes in machine-readable form in its own archive, and that Repology republishes on a page
per maintainer. They are here because "who maintains what" is not a question that can be asked
without them.

Two things to know. Fifty thousand of them are not addresses: where a repository publishes a
user name rather than an address Repology writes `name@aur`, `name@cpan`, `name@openvsx`, and
where it names nobody at all, `fallback-mnt-<repo>@repology` — which is how the largest
maintainer in the table comes to be `fallback-mnt-nix@repology`, with 83,687 projects. And 61%
of the rows are orphaned (`orphaned_at` set, `num_packages = 0`): addresses that no longer
appear anywhere, kept so that history still resolves. `WHERE orphaned_at IS NULL` leaves the
134,214 people maintaining something today.

## Vulnerabilities

Repology matches packages to the CVE catalogue through CPE, the naming scheme the catalogue
uses, which agrees with package names even less than package names agree with each other.
`repology_packages` carries the eight CPE fields where the repository supplies them,
`repology_project_cpe` is the hand-made binding for the projects where nobody does, and
`repology_vulnerable_cpes` has the version ranges. The `cpe_missing` rows in
`repology_problems` are the gap — the projects where the match cannot be made at all.

For the catalogue itself — descriptions, CVSS scores, references, the known-exploited list —
see [`cve`](../cve/). This dataset is the packaging side of the same question.

## Everything is a snapshot except the history

Fourteen of the fifteen tables are replaced whole every morning. There is no accumulation and
no `_files` ledger of units: the source is one 2.5 GB dump of a database that Repology itself
rebuilds hourly, and a row it deleted — an orphaned project, a link nothing points at — has to
leave here too. The run is eight minutes of downloading, eight of converting and about forty
of loading; a run that dies part way through skips what it already swapped in when it is
restarted.

The history that matters is inside the dump already, with its own timestamps:
`repology_project_releases` for when each version appeared, `repology_repo_versions` for what
each repository carried when, `repology_project_events` and `repology_version_events` for the
event stream, and the two `_history` tables for the counters. None of that is reconstructed
from our snapshots, and none of it is lost when the snapshot is replaced.

`repology_snapshot` is the exception and the record: one row per table per dump applied, which
is how to tell how fresh the rest is and to see a reload that went wrong.

## Timestamps

The dump writes timestamps in Repology's server zone, `+03`. Everything here is UTC, converted
at load, truncated to the second.

Every history column has a floor, set by the day Repology started keeping it, and a date at
the floor means "already there", not "happened then". They are not the same date for every
table: `repology_repository_history` starts 2017-03-09, `repology_statistics_history` on the
same day but with its link counters only from 2026-05-14, `repology_project_events` 2018-04-06,
`repology_projects.first_seen` 2018-03-01 (340,350 projects carry exactly that timestamp),
`repology_project_releases` and `repology_repo_versions` 2020-02-13, and
`repology_version_events` 2022-03-18.

## License

Repology's web application, updater and ruleset are GPLv3 or later, and the site says so:
*Code licensed under GPLv3+*. The word is **code**. Neither the site nor the dumps make any
license claim over the data, and the dump is published daily, documented, and accompanied by
instructions for loading it into your own PostgreSQL — which is an unambiguous invitation to
reuse the whole database.

What the data is, is facts: package names, version strings, URLs and maintainer addresses,
aggregated out of several hundred public repositories that each publish them in machine-readable
form. The aggregation and the name-matching ruleset are Repology's work and are credited here
and on the dataset page.

`robots.txt` on repology.org disallows everything for `User-agent: *`, and that restriction is
respected: nothing here is scraped from the website. The only request this dataset makes is one
`GET` a day for the published dump, with a user agent that says who we are.

## See also

- [`cve`](../cve/) — the vulnerability catalogue this one matches packages against
- [`clickhouse_git`](../clickhouse_git/) — the other end of the same pipeline, a single
  project's own history
- [`github_repositories`](../github_repositories/) — what upstream looks like before anyone
  packages it
- [`pwned_passwords`](../pwned_passwords/), [`rpki`](../rpki/) — the other security datasets
