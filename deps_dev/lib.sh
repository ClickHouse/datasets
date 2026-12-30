# deps.dev, Google's dependency-graph export, read from BigQuery by the server itself.
#
# Six tables here, the flat ones: 36.5 of the export's 36.9 billion rows. The other nine -
# PackageVersions, Advisories and the seven per-ecosystem Requirements tables, ~385 million rows -
# carry repeated records that do not flatten into columns (MavenRequirements would be 89 scalars
# of nonsense) and want unnesting to long format; they are not loaded yet.
#
# READ THROUGH `bigquery()` WITH THE STORAGE READ API, which ClickHouse gained in #137565. No
# Python, no Arrow plumbing and no `bq` in the read path: one INSERT ... SELECT per shard, with
# the WHERE pushed down to BigQuery. Measured here against the first version of this loader,
# which did the same work through the Python client:
#
#     Dependencies, the CARGO shard, 46,701,016 rows    5.03 s   9.28 M rows/s   (16 threads)
#     Projects, one snapshot, 5,477,639 rows            2.62 s   2.09 M rows/s
#     the same through `tabledata.list`                                 16,700 rows/s
#
# The pushdown is what makes it cheap as well as fast: the CARGO shard estimates 733 MB scanned
# out of a 763 GB partition, $0.0008 at the Storage Read API's $1.10/TB. With
# `bigquery_storage_read_api_filter_push_down = 0` the same query takes 53.87 s instead of 2.62.
#
# THE READ SESSION IS CREATED IN BQ_BILLING_PROJECT, which the named collection carries as
# `billing_project`. Opening a session needs `roles/bigquery.readSessionUser` in whichever project
# opens it - reading a public table needs no role, but a session is billed to its opener - and
# with no `billing_project` ClickHouse opens it in the project the service-account key names,
# clickhouse-public-datasets, which refuses setIamPolicy even to an owner, so the role cannot be
# granted where it would be needed. Naming the billing project also sends it as `userProject` on
# the REST call that fetches the schema, which is why `roles/serviceusage.serviceUsageConsumer`
# was granted beside it on 2026-12-21. The collection key and the two roles only work as a set;
# see lib/bigquery-credentials.sh and docs/task-bigquery-storage-read-api.md.

DEPS_DEV_COLLECTION="${DEPS_DEV_COLLECTION:-deps_dev_bq}"
DEPS_DEV_DATASET="${DEPS_DEV_DATASET:-deps_dev_v1}"
# One stream per thread, up to what BigQuery decides to hand out: 15 of the 16 asked for on a
# shard of Dependencies, and 1 for a small table whatever is asked.
DEPS_DEV_THREADS="${DEPS_DEV_THREADS:-16}"

# The ecosystems, which are also the shard key wherever the source is clustered by System.
DEPS_DEV_SYSTEMS="${DEPS_DEV_SYSTEMS:-CARGO GO MAVEN NPM NUGET PYPI RUBYGEMS}"

# Our six tables, smallest first - the order a load runs them in, and the list the snapshot pin
# and the monitor both iterate.
DEPS_DEV_TABLES="deps_dev_projects deps_dev_package_version_to_project deps_dev_package_version_hashes deps_dev_dependencies deps_dev_dependents deps_dev_dependency_graph_edges"

deps_dev_table() { printf "bigquery(%s, dataset='%s', table='%s')" "$DEPS_DEV_COLLECTION" "$DEPS_DEV_DATASET" "$1"; }
deps_dev_settings() { printf 'SETTINGS bigquery_use_storage_read_api = 1, max_threads = %s' "$DEPS_DEV_THREADS"; }

# deps_dev_snapshot - the snapshot this run loads, resolved once and then held.
#
# The stored value is a microsecond timestamp - 2026-11-30 21:00:59.457086 - which DISPLAYS as
# 21:00:59 in the `bq` CLI. An equality built from the displayed value matches nothing, and the
# Storage Read API reports that as an empty stream rather than an error, so every restriction
# below is a half-open range over the day and the precision cannot bite.
#
# Pinned while a load is in flight, for the reason pin_snapshot gives, and with one extra of our
# own: the six tables have to agree. A run that took the newest snapshot each time it asked would
# load Projects at one week and the dependency graph at the next if a Monday fell in between, and
# nothing downstream would be able to tell. So the pin is held while ANY of the six staging
# tables is still standing, not per table.
#
# The first version of this cached the date in a file that nothing ever cleared, which is fine
# for a one-shot populate and wrong for an update: every later run would have re-read the same
# file and concluded there was nothing new, for ever.
deps_dev_snapshot() {
    [ -z "${DEPS_DEV_SNAPSHOT:-}" ] || { printf '%s' "$DEPS_DEV_SNAPSHOT"; return 0; }
    local latest staging=__none__ t
    latest="$(ch_query "SELECT toDate(max(Time)) FROM $(deps_dev_table Snapshots)")" \
        || die "could not read the deps.dev snapshot list from BigQuery"
    [ -n "$latest" ] || die "the deps.dev snapshot list came back empty"
    for t in $DEPS_DEV_TABLES; do
        if table_exists "${t}_staging"; then staging="${t}_staging"; break; fi
    done
    DEPS_DEV_SNAPSHOT="$(pin_snapshot "$WORK_DIR/snapshot" "$staging" "$latest")"
    printf '%s' "$DEPS_DEV_SNAPSHOT"
}

# deps_dev_loaded_snapshot - the OLDEST snapshot any of the six tables holds, or empty if the
# dataset is not loaded.
#
# The oldest, not Projects'. The first version of this read Projects alone, on the reasoning that
# every table carries the same date - which is true of a finished load and false of an
# interrupted one. Tables are swapped in smallest first, so Projects is the first to move and the
# worst possible witness: on 2026-12-24 a run was killed while compacting the edge table's
# staging, having already swapped the other five, and the next run asked Projects, was told
# 2026-12-21, and reported "nothing to do" with 18.5 billion edges still at 2026-11-30 and a
# verified 19.08-billion-row staging table sitting beside them. It exited 0.
#
# min() over the six makes a half-finished update look unfinished, which is what it is.
deps_dev_loaded_snapshot() {
    local t oldest="" d
    for t in $DEPS_DEV_TABLES; do
        table_exists "$t" || return 0
        [ "$(table_rows "$t")" != 0 ] || return 0
        d="$(ch_query "SELECT max(snapshot) FROM \`$DB\`.\`$t\`")" || return 0
        [ -n "$d" ] || return 0
        if [ -z "$oldest" ] || [ "$d" \< "$oldest" ]; then oldest="$d"; fi
    done
    printf '%s' "$oldest"
}

# deps_dev_day_restriction <date> [extra]   - the WHERE, in ClickHouse SQL; it is pushed down.
deps_dev_day_restriction() {
    local d="$1" extra="${2:-}"
    printf "SnapshotAt >= toDateTime64('%s 00:00:00', 6) AND SnapshotAt < toDateTime64('%s 00:00:00', 6) + INTERVAL 1 DAY%s" \
        "$d" "$d" "${extra:+ AND $extra}"
}

# deps_dev_expected <bq table> <date> - rows in that snapshot, from partition metadata.
#
# Still the `bq` CLI: this reads INFORMATION_SCHEMA, which is a view, and views are readable
# through neither BigQuery API from ClickHouse. It is free and exact, which is what a completeness
# check wants.
deps_dev_expected() {
    printf '%s\n' "SELECT MAX_BY(total_rows, partition_id)
             FROM \`bigquery-public-data.$DEPS_DEV_DATASET.INFORMATION_SCHEMA.PARTITIONS\`
             WHERE table_name = '$1' AND partition_id = FORMAT_DATE('%Y%m%d', DATE '$2')" \
        | bq --quiet --project_id="$BQ_BILLING_PROJECT" query --use_legacy_sql=false --format=csv 2>/dev/null \
        | tail -1
}

# deps_dev_load <clickhouse table> <bq table> <select list> <shard mode>
#
# shard mode is `none`, or `system` for one shard per ecosystem. Sharding keeps a failure small
# and is free where the source is clustered by System, which prunes rather than rescans: NPM alone
# is 81% of the edges. Dependents has no clustering, so its shards rescan the partition - about $6
# at $1.10/TB, against a single read session for 8.5 billion rows, which expires before it ends.
deps_dev_load() {
    local dst="$1" src="$2" select="$3" mode="$4"
    local day; day="$(deps_dev_snapshot)"

    # Already there. A table only carries `day` if its own load finished, because the swap
    # happens after the count has matched BigQuery - so this is safe to trust, and it is what
    # makes a resumed update cheap: the run that died on the edge table in December 2026 had
    # five tables and six hours of reading behind it, none of which needed doing again.
    if table_exists "$dst" && [ "$(table_rows "$dst")" != 0 ] \
       && [ "$(ch_query "SELECT min(snapshot) = max(snapshot) AND max(snapshot) = toDate('$day') FROM \`$DB\`.\`$dst\`")" = 1 ]; then
        log "$dst: already at $day"
        return 0
    fi

    local marks="$WORK_DIR/$dst.done.d"; mkdir -p "$marks"
    local staging; staging="$(deps_dev_staging "$dst")"

    local shards=() s
    if [ "$mode" = system ]; then for s in $DEPS_DEV_SYSTEMS; do shards+=("$s"); done
    else shards+=("_all"); fi

    for s in "${shards[@]}"; do
        [ ! -e "$marks/$s" ] || continue
        local restrict
        if [ "$s" = _all ]; then restrict="$(deps_dev_day_restriction "$day")"
        else restrict="$(deps_dev_day_restriction "$day" "System = '$s'")"; fi
        log "$dst: reading $src shard $s"
        ch_query "INSERT INTO \`$DB\`.\`$staging\`
                  SELECT $select FROM $(deps_dev_table "$src")
                  WHERE $restrict
                  $(deps_dev_settings)" \
            || die "$dst: shard $s failed"
        touch "$marks/$s"
    done

    local got want
    got="$(ch_query "SELECT count() FROM \`$DB\`.\`$staging\`")"
    # `|| die` because a failing `cmd | tail -1` under the global pipefail otherwise ends the run
    # with no message at all - this loader restarted seventy times saying only "exited with code 1".
    want="$(deps_dev_expected "$src" "$day")" || die "$dst: could not ask BigQuery how many rows to expect"
    [ -n "$want" ] || die "$dst: BigQuery returned no row count for $src at $day"
    log "$dst: $(printf "%'d" "$got") rows staged, BigQuery reports $(printf "%'d" "$want")"
    [ "$got" = "$want" ] || die "$dst: staged $got rows against the source's $want"
    replace_from_staging "$dst" "$staging"
    rm -rf "$marks"
    log "$dst: $(printf "%'d" "$(table_rows "$dst")") rows"
}

# deps_dev_staging <table> - a staging table kept across runs; the shard marks say what is in it.
deps_dev_staging() {
    local t="$1" s="${1}_staging"
    table_exists "$s" || create_staging "$t" "$s" >/dev/null
    echo "$s"
}

# deps_dev_load_all - the six tables, smallest first.
#
# Shared by populate and update because they do the same thing: every table holds exactly one
# snapshot and every load is a full replace, so "catch up with this week" and "load it the first
# time" are the same six statements. Smallest first, so a schema or credential problem shows up
# in seconds rather than after an hour of the dependency graph.
deps_dev_load_all() {
    deps_dev_load deps_dev_projects Projects "
        toDate(SnapshotAt) AS snapshot, Type AS type, Name AS name,
        ifNull(OpenIssuesCount, 0)::UInt32 AS open_issues_count,
        ifNull(StarsCount, 0)::UInt32 AS stars_count,
        ifNull(ForksCount, 0)::UInt32 AS forks_count,
        Licenses AS licenses,
        ifNull(Description, '') AS description,
        ifNull(Homepage, '') AS homepage,
        ifNull(OSSFuzz.LineCount, 0)::UInt64 AS ossfuzz_line_count,
        ifNull(OSSFuzz.LineCoverCount, 0)::UInt64 AS ossfuzz_line_cover_count,
        ifNull(toDate(OSSFuzz.Date), toDate('1970-01-01')) AS ossfuzz_date,
        ifNull(OSSFuzz.ConfigURL, '') AS ossfuzz_config_url" none

    deps_dev_load deps_dev_package_version_to_project PackageVersionToProject "
        toDate(SnapshotAt) AS snapshot, System AS system, Name AS name, Version AS version,
        ProjectType AS project_type, ProjectName AS project_name,
        RelationProvenance AS relation_provenance, RelationType AS relation_type" system

    # base64Decode, not hex() alone. BigQuery's BYTES does not reach ClickHouse as bytes: it
    # arrives as the base64 TEXT of the digest, so hex() produced the hex of that text -
    # 5A78...3D, which is 'ZxfU...=' spelled out. It is valid hex of an even length, so it
    # passed every check the monitor had, and the one query the table exists for - here is a
    # SHA-256, which package is it - silently matched nothing for anyone who pasted a real
    # digest. Caught 2026-12-24 by reading a row.
    deps_dev_load deps_dev_package_version_hashes PackageVersionHashes "
        toDate(SnapshotAt) AS snapshot, hex(base64Decode(Hash)) AS hash, HashType AS hash_type,
        System AS system, Name AS name, Version AS version" none

    deps_dev_load deps_dev_dependencies Dependencies "
        toDate(SnapshotAt) AS snapshot, System AS system, Name AS name, Version AS version,
        Dependency.System AS dep_system, Dependency.Name AS dep_name, Dependency.Version AS dep_version,
        ifNull(MinimumDepth, 0)::UInt16 AS minimum_depth" system

    deps_dev_load deps_dev_dependents Dependents "
        toDate(SnapshotAt) AS snapshot, System AS system, Name AS name, Version AS version,
        Dependent.System AS dependent_system, Dependent.Name AS dependent_name,
        Dependent.Version AS dependent_version,
        ifNull(MinimumDepth, 0)::UInt16 AS minimum_depth,
        ifNull(DependentIsHighestReleaseWithResolution, false) AS dependent_is_highest_release_with_resolution" system

    deps_dev_load deps_dev_dependency_graph_edges DependencyGraphEdges "
        toDate(SnapshotAt) AS snapshot, System AS system, Name AS name, Version AS version,
        Requirement AS requirement,
        From.System AS from_system, From.Name AS from_name, From.Version AS from_version,
        To.System AS to_system, To.Name AS to_name, To.Version AS to_version" system
}
