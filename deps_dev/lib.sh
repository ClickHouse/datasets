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
# THE SESSION IS CREATED IN THE SERVICE ACCOUNT'S OWN PROJECT, because the key names it as
# `project_id` and no `billing_project` is set. That account needs `roles/bigquery.readSessionUser`
# there: reading a public table needs no role, but opening a read session does, and it is billed
# to whoever opens it. Setting `billing_project` looks like the answer and is not - it is also
# sent as `userProject` on the REST call that fetches the schema, which needs
# `serviceusage.services.use`, so it trades one permission error for another.
# See docs/task-bigquery-storage-read-api.md.

DEPS_DEV_COLLECTION="${DEPS_DEV_COLLECTION:-deps_dev_bq}"
DEPS_DEV_DATASET="${DEPS_DEV_DATASET:-deps_dev_v1}"
# One stream per thread, up to what BigQuery decides to hand out: 15 of the 16 asked for on a
# shard of Dependencies, and 1 for a small table whatever is asked.
DEPS_DEV_THREADS="${DEPS_DEV_THREADS:-16}"

# The ecosystems, which are also the shard key wherever the source is clustered by System.
DEPS_DEV_SYSTEMS="${DEPS_DEV_SYSTEMS:-CARGO GO MAVEN NPM NUGET PYPI RUBYGEMS}"

deps_dev_table() { printf "bigquery(%s, dataset='%s', table='%s')" "$DEPS_DEV_COLLECTION" "$DEPS_DEV_DATASET" "$1"; }
deps_dev_settings() { printf 'SETTINGS bigquery_use_storage_read_api = 1, max_threads = %s' "$DEPS_DEV_THREADS"; }

# deps_dev_snapshot - the newest snapshot date.
#
# The stored value is a microsecond timestamp - 2026-11-30 21:00:59.457086 - which DISPLAYS as
# 21:00:59 in the `bq` CLI. An equality built from the displayed value matches nothing, and the
# Storage Read API reports that as an empty stream rather than an error, so every restriction
# below is a half-open range over the day and the precision cannot bite.
deps_dev_snapshot() {
    local f="$WORK_DIR/snapshot" t
    [ ! -s "$f" ] || { cat "$f"; return 0; }
    t="$(ch_query "SELECT toDate(max(Time)) FROM $(deps_dev_table Snapshots)")" \
        || die "could not read the deps.dev snapshot list from BigQuery"
    [ -n "$t" ] || die "the deps.dev snapshot list came back empty"
    mkdir -p "$WORK_DIR"; printf '%s' "$t" > "$f"
    cat "$f"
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
