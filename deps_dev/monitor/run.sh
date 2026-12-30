#!/usr/bin/env bash
# runner: inline
# timeout: 2h
# The completeness check that matters is the one the load already does - every table's row count
# against BigQuery's own partition metadata - so this re-runs it against what is actually in the
# tables rather than against a staging table that has since been swapped away. The rest is about
# the one failure mode a full-replace loader has: six tables that stop agreeing with each other.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

assert_min_rows deps_dev_projects 5000000
assert_min_rows deps_dev_package_version_to_project 200000000
assert_min_rows deps_dev_package_version_hashes 800000000
assert_min_rows deps_dev_dependencies 8000000000
assert_min_rows deps_dev_dependents 8000000000
assert_min_rows deps_dev_dependency_graph_edges 18000000000

# Every row of every table carries the snapshot it came from, and all six are loaded from the
# same one. They can only disagree if a run died between two of the swaps, which leaves the
# collection on a mixture of this week and last - readable, self-consistent per table, and wrong
# as a graph: an edge pointing at a version the newer Projects no longer lists.
#
# The column is one constant value per table, so min and max cost almost nothing to read even
# over 18.5 billion rows: it compresses to very little and nothing else is touched.
for t in $DEPS_DEV_TABLES; do
    assert_query "$t holds exactly one snapshot" "
        SELECT min(snapshot) = max(snapshot) FROM \`$DB\`.\`$t\`"
done
union=""
for t in $DEPS_DEV_TABLES; do
    [ -z "$union" ] || union="$union UNION ALL "
    union="$union SELECT max(snapshot) AS s FROM \`$DB\`.\`$t\`"
done
assert_query "all six tables hold the same snapshot" "SELECT uniqExact(s) = 1 FROM ($union)"

# deps.dev publishes every Monday and update runs on the Tuesday, so three weeks behind means two
# runs have been skipped or have failed quietly. Not tighter than that: a run takes most of a day,
# a missed Tuesday is caught the next week, and a monitor that cries at eight days would be noise.
assert_query "the snapshot is no more than three weeks old" "
    SELECT max(snapshot) >= today() - 21 FROM \`$DB\`.deps_dev_projects"

# The load checked this before each swap; this checks the table that is live now, which is not the
# same statement. INFORMATION_SCHEMA is free and exact, and it is a view, so it is readable through
# neither BigQuery API from ClickHouse - hence the `bq` CLI here, as in the loader.
require_config BQ_BILLING_PROJECT
export BQ_BILLING_PROJECT
day="$(ch_query "SELECT max(snapshot) FROM \`$DB\`.deps_dev_projects")" || day=""
if [ -z "$day" ]; then
    monitor_fail "could not read the loaded snapshot, so nothing was checked against BigQuery"
else
    for pair in deps_dev_projects:Projects \
                deps_dev_package_version_to_project:PackageVersionToProject \
                deps_dev_package_version_hashes:PackageVersionHashes \
                deps_dev_dependencies:Dependencies \
                deps_dev_dependents:Dependents \
                deps_dev_dependency_graph_edges:DependencyGraphEdges; do
        t="${pair%%:*}"; src="${pair##*:}"
        want="$(deps_dev_expected "$src" "$day")" || true
        if [ -z "$want" ]; then
            monitor_fail "$t: BigQuery would not say how many rows $src has at $day"
            continue
        fi
        assert_query "$t holds BigQuery's row count for $src" "SELECT count() = $want FROM \`$DB\`.\`$t\`"
    done
fi

# Dependencies and Dependents are the same resolved graph read from its two ends, so the two
# tables are the same size. They were, exactly, at 2026-11-30: 8,477,126,811 each. Equality rather
# than a tolerance, because there is no mechanism that would make them differ by a little - if
# they differ at all, one of them is a different snapshot or a short load.
assert_query "dependencies and dependents are the same size" "
    SELECT (SELECT count() FROM \`$DB\`.deps_dev_dependencies)
         = (SELECT count() FROM \`$DB\`.deps_dev_dependents)"

# The ecosystem list is the shard key: a system outside it means a shard was read that the loader
# does not know about, and - worse - that the sharded loads have been silently skipping it.
# Checked on the small table, where it costs nothing; the shard key is the same for all of them.
assert_query "systems are the seven the loader shards by" "
    SELECT countIf(system NOT IN ('$(echo $DEPS_DEV_SYSTEMS | sed "s/ /','/g")')) = 0
    FROM \`$DB\`.deps_dev_package_version_to_project"

# Hosts, from the source's own vocabulary. A new one appearing is not an error, but it is a
# schema change worth noticing, and 1% leaves room for one without failing on a handful.
assert_query "projects are hosted where deps.dev says they are" "
    SELECT countIf(type NOT IN ('GITHUB', 'GITLAB', 'BITBUCKET')) / count() < 0.01
    FROM \`$DB\`.deps_dev_projects"

# A digest of the width its type says, in hex. The first version of this check asked only that
# the column was hex of an even length, and that is exactly what the bug it was meant to catch
# looked like: BigQuery's BYTES arrives base64-encoded, so hex(Hash) stored the hex of
# 'ZxfU...=' - 88 characters where SHA-256 has 64. Check the width against the type, or the
# check cannot tell a digest from a spelling of one.
#
# Read from the two ends of the sort key rather than sampled across it. `WHERE rand() % 1000 = 0`
# was the first attempt and it is not a sample at all - rand() prunes nothing, so it reads the
# whole 848-million-row hash column and took over three minutes. `hash` is the first column of
# the ORDER BY, so a LIMIT at either end touches a handful of granules, and raw bytes where hex
# is expected would show up at both ends at once.
assert_query "hashes are hex digests of the width their type says" "
    WITH ends AS (
        SELECT hash, hash_type FROM \`$DB\`.deps_dev_package_version_hashes ORDER BY hash ASC LIMIT 100000
        UNION ALL
        SELECT hash, hash_type FROM \`$DB\`.deps_dev_package_version_hashes ORDER BY hash DESC LIMIT 100000)
    SELECT countIf(NOT match(hash, '^[0-9A-F]+\$')) = 0
       AND countIf(length(hash) != multiIf(hash_type = 'MD5', 32, hash_type = 'SHA1', 40,
                                           hash_type = 'SHA256', 64, hash_type = 'SHA512', 128, 0)) = 0
       AND uniqExact(hash_type) = 4
    FROM ends"

monitor_finish
