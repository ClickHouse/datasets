# deps.dev, Google's dependency-graph export, read from BigQuery.
#
# Six tables here, the flat ones: 36.5 of the export's 36.9 billion rows. The other nine -
# PackageVersions, Advisories and the seven per-ecosystem Requirements tables, ~385 million rows -
# carry repeated records that do not flatten into columns (MavenRequirements would be 89 scalars
# of nonsense) and want unnesting to long format; they are not loaded yet.
#
# Read through the BigQuery Storage Read API, not `bq query`: 1,528,171 rows/s against 6,906 on
# this machine, and $1.10/TB against $6.25/TB. See docs/task-bigquery-storage-read-api.md, and
# note that it needs `bigquery.readsessions.create`, which query access does not imply.

DEPS_DEV_PROJECT="${DEPS_DEV_PROJECT:-bigquery-public-data}"
DEPS_DEV_DATASET="${DEPS_DEV_DATASET:-deps_dev_v1}"
DEPS_DEV_STREAMS="${DEPS_DEV_STREAMS:-16}"
# gcloud keeps a readable copy of the same service-account key that /etc/datasets/gcp-crux-key.json
# holds for the ClickHouse user; this process runs as ubuntu and cannot read the latter.
DEPS_DEV_KEY_FILE="${DEPS_DEV_KEY_FILE:-$HOME/.config/gcloud/legacy_credentials/crux-reader@clickhouse-public-datasets.iam.gserviceaccount.com/adc.json}"
export DEPS_DEV_KEY_FILE DEPS_DEV_STREAMS

# The ecosystems, which are also the shard key wherever the source is clustered by System.
DEPS_DEV_SYSTEMS="${DEPS_DEV_SYSTEMS:-CARGO GO MAVEN NPM NUGET PYPI RUBYGEMS}"

bq_json() { # bq_json <sql>   - run a query, return the first column of the first row
    printf '%s\n' "$1" | bq --quiet --project_id="$BQ_BILLING_PROJECT" query \
        --use_legacy_sql=false --format=csv 2>/dev/null | tail -1
}

# deps_dev_snapshot - the newest snapshot timestamp, exactly as stored.
#
# To the microsecond, and that matters: `Snapshots.Time` DISPLAYS as 2026-11-30 21:00:59 and IS
# 2026-11-30 21:00:59.457086. An equality built from the displayed value matches nothing, and the
# Storage Read API reports that as an empty stream rather than an error. Every restriction here is
# a half-open range over the day instead, so the precision cannot bite.
deps_dev_snapshot() {
    local f="$WORK_DIR/snapshot"
    [ ! -s "$f" ] || { cat "$f"; return 0; }
    local t
    t="$(bq_json "SELECT CAST(MAX(Time) AS STRING) FROM \`$DEPS_DEV_PROJECT.$DEPS_DEV_DATASET.Snapshots\`")" \
        || die "could not reach BigQuery for the deps.dev snapshot list"
    [ -n "$t" ] || die "could not read the deps.dev snapshot list"
    mkdir -p "$WORK_DIR"; printf '%s' "${t%% *}" > "$f"   # the date is all the range needs
    cat "$f"
}

# deps_dev_day_restriction <date> [extra]
deps_dev_day_restriction() {
    local d="$1" extra="${2:-}"
    printf "SnapshotAt >= TIMESTAMP '%s' AND SnapshotAt < TIMESTAMP_ADD(TIMESTAMP '%s', INTERVAL 1 DAY)%s" \
        "$d" "$d" "${extra:+ AND $extra}"
}

# deps_dev_expected <bq table> <date> - rows in that snapshot, from partition metadata (free).
deps_dev_expected() {
    bq_json "SELECT MAX_BY(total_rows, partition_id)
             FROM \`$DEPS_DEV_PROJECT.$DEPS_DEV_DATASET.INFORMATION_SCHEMA.PARTITIONS\`
             WHERE table_name = '$1' AND partition_id = FORMAT_DATE('%Y%m%d', DATE '$2')"
}

# deps_dev_load <clickhouse table> <bq table> <column map> <shard mode>
#
# shard mode is `none`, or `system` for one shard per ecosystem. Sharding is what keeps a unit
# small enough to lose: a read session cannot be resumed, only recreated, and it expires well
# before eight billion rows have gone through one. Dependents is sharded the same way even though
# it is the one big table with no clustering, so each shard rescans the partition - about $6 at
# the Storage Read API's $1.10/TB, which is the cheaper mistake.
deps_dev_load() {
    local dst="$1" src="$2" map="$3" mode="$4"
    local day; day="$(deps_dev_snapshot)"
    local marks="$WORK_DIR/$dst.done.d"; mkdir -p "$marks"
    local staging; staging="$(resume_staging_plain "$dst")"

    local shards=() s
    if [ "$mode" = system ]; then for s in $DEPS_DEV_SYSTEMS; do shards+=("$s"); done
    else shards+=("_all"); fi

    for s in "${shards[@]}"; do
        [ ! -e "$marks/$s" ] || continue
        local restrict
        if [ "$s" = _all ]; then restrict="$(deps_dev_day_restriction "$day")"
        else restrict="$(deps_dev_day_restriction "$day" "System = '$s'")"; fi
        log "$dst: reading $src shard $s"
        # common.sh already sets `pipefail`, so the reader's failure cannot be hidden by `ch`
        # succeeding on a short stream. That same global is why every `cmd | tail -1` in this
        # file needs an explicit `|| die`: without one the assignment simply ends the run, and
        # `set -e` prints nothing. Seventy restarts of this loader said only "exited with code 1".
        python3 "$DATASET_DIR/read_shard.py" --table "$src" --restriction "$restrict" \
                --map "$map" --streams "$DEPS_DEV_STREAMS" \
            | ch --query "INSERT INTO \`$DB\`.\`$staging\` FORMAT ArrowStream" \
            || die "$dst: shard $s failed"
        touch "$marks/$s"
    done

    local got want
    got="$(ch_query "SELECT count() FROM \`$DB\`.\`$staging\`")"
    # Not `want=$(...)` bare: if the query fails this has to say so, rather than let an empty
    # answer read as a mismatch - or, with pipefail on, end the run with no message at all.
    want="$(deps_dev_expected "$src" "$day")" || die "$dst: could not ask BigQuery how many rows to expect"
    [ -n "$want" ] || die "$dst: BigQuery returned no row count for $src at $day"
    log "$dst: $(printf "%'d" "$got") rows staged, BigQuery reports $(printf "%'d" "$want")"
    [ "$got" = "$want" ] || die "$dst: staged $got rows against the source's $want"
    replace_from_staging "$dst" "$staging"
    rm -rf "$marks"
    log "$dst: $(printf "%'d" "$(table_rows "$dst")") rows"
}

# resume_staging_plain <table> - a staging table kept across runs, with no index to compare to.
# The package corpora's resume_staging checks the staging against the source index; here the
# shard marks are the record of what is in it, so it only has to exist.
resume_staging_plain() {
    local t="$1" s="${1}_staging"
    table_exists "$s" || create_staging "$t" "$s" >/dev/null
    echo "$s"
}
