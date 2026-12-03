#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows repology_repositories 500
assert_min_rows repology_packages 4500000
assert_min_rows repology_projects 2000000
assert_min_rows repology_maintainers 250000
assert_min_rows repology_links 10000000
assert_min_rows repology_problems 500000
assert_min_rows repology_project_releases 20000000
assert_min_rows repology_repo_versions 25000000
assert_min_rows repology_project_events 20000000
assert_min_rows repology_version_events 2000000
assert_min_rows repology_repository_history 5000000
assert_min_rows repology_statistics_history 50000
assert_min_rows repology_project_cpe 3000
assert_min_rows repology_vulnerable_cpes 100000

# The dataset is one dump, replaced whole. Every table must come from the same one, or a run
# died half way and the tables disagree with each other.
# Pinned to the newest dump rather than to a time window. The ledger accumulates, so once a
# second dump has been loaded there are two within any 24 hours and a window-based check fails
# for the rest of the day - which it did on 2026-11-11, the morning after the first load.
assert_query "every table comes from the same dump" "
    SELECT count() = 14 FROM \`$DB\`.repology_snapshot FINAL
    WHERE dump = (SELECT argMax(dump, loaded_at) FROM \`$DB\`.repology_snapshot FINAL)"
assert_query "the ledger counted what the tables hold" "
    SELECT countIf(rows != actual) = 0 FROM (
        SELECT s.rows AS rows, t.total_rows AS actual
        FROM (SELECT table, rows FROM \`$DB\`.repology_snapshot FINAL
              WHERE dump = (SELECT argMax(dump, loaded_at) FROM \`$DB\`.repology_snapshot FINAL)) AS s
        INNER JOIN (SELECT name, total_rows FROM system.tables WHERE database = '$DB') AS t
        ON s.table = t.name)"
assert_fresh repology_snapshot generated '3 DAY'

# Dumps are kept for a week upstream, so a gap of more than that means the loader stopped
# rather than the source.
assert_query "the dumps loaded are consecutive days" "
    SELECT ifNull(max(gap), 0) <= 3 FROM (
        SELECT dateDiff('day', lagInFrame(generated, 1, generated) OVER (ORDER BY generated),
                        generated) AS gap
        FROM (SELECT DISTINCT generated FROM \`$DB\`.repology_snapshot FINAL
              WHERE generated > now() - INTERVAL 30 DAY ORDER BY generated))"

# The reason the dataset exists: packages from different repositories collapsed onto one
# project name. If the ruleset were not being applied, every package would be its own project.
assert_query "the big projects are in many repositories" "
    SELECT max(num_families) > 50 FROM \`$DB\`.repology_projects"
assert_query "a package belongs to a project that exists" "
    SELECT countIf(p.project = '') = 0 FROM (
        SELECT DISTINCT project FROM \`$DB\`.repology_packages LIMIT 10000) AS q
    LEFT JOIN \`$DB\`.repology_projects AS p ON q.project = p.project"
assert_query "firefox is packaged by at least thirty families" "
    SELECT uniqExact(family) >= 30 FROM \`$DB\`.repology_packages WHERE project = 'firefox'"
assert_query "Debian, Fedora, Arch, FreeBSD and Nix are all here" "
    SELECT uniqExact(family) = 5 FROM \`$DB\`.repology_repositories
    WHERE family IN ('debuntu', 'fedora', 'arch', 'freebsd', 'nix') AND state = 'active'
      AND num_packages > 1000"

# versionclass decoding. A number instead of a name means Repology added a status.
assert_query "every package status decoded to a name" "
    SELECT countIf(match(status, '^[0-9]+\$')) = 0 FROM \`$DB\`.repology_packages"
assert_query "the statuses are the ten Repology defines" "
    SELECT uniqExact(status) <= 11 AND countIf(status = 'newest') > 100000
    FROM \`$DB\`.repology_packages"
assert_query "most packages are compared rather than unique" "
    SELECT countIf(status IN ('newest', 'outdated', 'devel', 'legacy')) / count() > 0.2
    FROM \`$DB\`.repology_packages WHERE NOT shadow"

# The link table is the other half of packages; a packages row pointing at a link id that is
# not there means the two tables came from different dumps.
assert_query "package links resolve" "
    SELECT countIf(l.link_id = 0) / count() < 0.001 FROM (
        SELECT arrayJoin(links).2 AS id FROM \`$DB\`.repology_packages LIMIT 20000) AS q
    LEFT JOIN \`$DB\`.repology_links AS l ON q.id = l.link_id"
assert_query "link statuses are HTTP codes or Repology codes" "
    SELECT countIf(ipv4_status > 999 OR ipv4_status < -600) = 0 FROM \`$DB\`.repology_links"
# The IPv6-first behaviour: a -3 on IPv4 must mean the IPv6 check succeeded, or the effective
# status that every link query reconstructs is wrong.
assert_query "every -3 on IPv4 has an IPv6 success behind it" "
    SELECT countIf(ipv4_status = -3 AND ipv6_status != 200) = 0 FROM \`$DB\`.repology_links"

# Timestamp conversion. The dump writes +03; a run that stopped subtracting the offset, or
# started parsing the fractional seconds as something else, shows up as a future date.
assert_query "no timestamp is in the future" "
    SELECT max(ts) <= now() + INTERVAL 1 DAY FROM \`$DB\`.repology_version_events"
# Each history table has its own floor, set by the day Repology started keeping it. A floor
# that moves forward means the dump lost its history, which has happened upstream before.
assert_query "the version timeline still starts in February 2020" "
    SELECT min(start_ts) < '2020-03-01' FROM \`$DB\`.repology_project_releases
    WHERE start_ts > '2000-01-01'"
assert_query "repository history still starts in 2017" "
    SELECT min(ts) < '2017-06-01' FROM \`$DB\`.repology_repository_history"
assert_query "the release calendar still starts in March 2022" "
    SELECT min(ts) < '2022-04-01' FROM \`$DB\`.repology_version_events"

# The two tables keyed by repository_id in the dump are rewritten to names; '#123' is the
# marker convert.py leaves when the id was not in the repositories table.
assert_query "every history row names a repository" "
    SELECT countIf(startsWith(repo, '#')) = 0 FROM \`$DB\`.repology_repository_history"
assert_query "every tracked version names a repository" "
    SELECT countIf(startsWith(repo, '#')) = 0 FROM \`$DB\`.repology_repo_versions"

# Array parsing. Maintainers and licenses come out of PostgreSQL array literals, and a parser
# that lost its quoting would leave braces and quotes inside the elements.
assert_query "maintainer arrays parsed" "
    SELECT countIf(arrayExists(m -> startsWith(m, '{') OR endsWith(m, '}'), maintainers)) = 0
    FROM \`$DB\`.repology_packages WHERE notEmpty(maintainers)"
assert_query "most packages name a maintainer" "
    SELECT countIf(notEmpty(maintainers)) / count() > 0.3 FROM \`$DB\`.repology_packages"
assert_query "licenses are populated" "
    SELECT countIf(notEmpty(licenses)) > 500000 FROM \`$DB\`.repology_packages"

monitor_finish
