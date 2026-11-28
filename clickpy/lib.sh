# ClickPy (https://clickpy.clickhouse.com) runs on the ClickHouse Cloud service in CLICKPY_CH_*
# (config.env), database `pypi`. Its pipeline exports each day of PyPI's BigQuery download log to
# Parquet in a private GCS bucket and loads it into pypi.pypi; this dataset copies that table and
# builds the aggregates from it here. See README.md for why the bucket and BigQuery are not used.
#
# THE SOURCE IS A PRODUCTION SERVICE. It serves clickpy.clickhouse.com, it is shared with ClickGems,
# and it runs at its memory limit: on 2026-11-28 three of the first eight test reads failed with
# "(total) memory limit exceeded" while using 270 MiB themselves - victims of the service's own
# load, not the cause of it. So every read is capped in threads and memory, and a unit that fails
# is retried rather than fatal. Such a read can also stall for ~80 s before its first row (twice
# on 2026-11-28, then 0.2-0.5 s for the same ranges); that is the service, not the range.

source "$REPO_ROOT/lib/cloud-import.sh"
CLOUD_PREFIX=CLICKPY
CLOUD_DB=pypi

# ZSTD on the wire, not the default LZ4, measured on one day of `requests` (56 M rows, 3.31 GB of
# Native): LZ4 sent 709 MiB, ZSTD 191.5 MiB, in the same server time. That is the difference
# between about 34 TiB and about 9 TiB of egress out of GCP for the history. The price is client
# CPU here - one ZSTD stream decompresses at ~2.6 M rows/s against LZ4's ~5.3 M, and that is
# what bounds a unit's copy (two insert threads instead of one changed 105 s to 97 s on 254 M
# rows) - which parallel units pay for. CLICKPY_WIRE=lz4 doubles the speed of a stream and
# multiplies the egress by 3.7.
cp_cloud() {
    cloud_client --network_compression_method "${CLICKPY_WIRE:-zstd}" \
        --max_threads "${CLICKPY_CLOUD_THREADS:-4}" \
        --max_memory_usage "${CLICKPY_CLOUD_MEMORY:-4000000000}" "$@"
}

# The aggregates, as <table>|<built from>|<SELECT list>|<GROUP BY>. Each is ClickPy's materialized
# view of the same name; see the table's .sql. They are built from the staged raw rows of a unit,
# never copied from the source, because the source's aggregates do not agree with its own raw
# table: for clickhouse-connect up to 2026-11-26 every one of them was 33,272 to 61,608 downloads
# off the raw count of 415 M, each by a different amount.
#
# Only the finest of each family reads the raw rows (`raw`); the rest are sums over one of those,
# which hold about 1% as many rows. Same numbers, a third of the scans: on a 254 M-row unit the
# fourteen raw GROUP BYs took ~50 s between them. Order matters - a table is built before anything
# that is built from it.
CP_AGGS=(
    "clickpy_pypi_downloads_per_day_by_version_by_installer_by_type_by_country|raw|project, version, date, installer, type, country_code, count() AS count|project, version, date, installer, type, country_code"
    "clickpy_pypi_downloads_per_day_by_version_by_python_by_country|raw|date, project, version, python_minor, country_code, count() AS count|date, project, version, python_minor, country_code"
    "clickpy_pypi_downloads_per_day_by_version_by_system_by_country|raw|date, project, version, system, country_code, count() AS count|date, project, version, system, country_code"
    "clickpy_pypi_downloads_per_day_by_version_by_python|clickpy_pypi_downloads_per_day_by_version_by_python_by_country|date, project, version, python_minor, sum(count) AS count|date, project, version, python_minor"
    "clickpy_pypi_downloads_per_day_by_version_by_system|clickpy_pypi_downloads_per_day_by_version_by_system_by_country|date, project, version, system, sum(count) AS count|date, project, version, system"
    "clickpy_pypi_downloads_per_day_by_version_by_installer_by_type|clickpy_pypi_downloads_per_day_by_version_by_installer_by_type_by_country|project, version, date, installer, type, sum(count) AS count|project, version, date, installer, type"
    "clickpy_pypi_downloads_per_day_by_version_by_country|clickpy_pypi_downloads_per_day_by_version_by_installer_by_type_by_country|date, project, version, country_code, sum(count) AS count|date, project, version, country_code"
    "clickpy_pypi_downloads_per_day_by_version_by_file_type|clickpy_pypi_downloads_per_day_by_version_by_installer_by_type_by_country|date, project, version, type, sum(count) AS count|date, project, version, type"
    "clickpy_pypi_downloads_per_day_by_version|clickpy_pypi_downloads_per_day_by_version_by_installer_by_type|date, project, version, sum(count) AS count|date, project, version"
    "clickpy_pypi_downloads_per_day|clickpy_pypi_downloads_per_day_by_version|date, project, sum(count) AS count|date, project"
    "clickpy_pypi_downloads_by_version|clickpy_pypi_downloads_per_day_by_version|project, version, sum(count) AS count|project, version"
    "clickpy_pypi_downloads|clickpy_pypi_downloads_per_day|project, sum(count) AS count|project"
    "clickpy_pypi_downloads_per_month|clickpy_pypi_downloads_per_day|toStartOfMonth(date) AS month, project, sum(count) AS count|month, project"
    "clickpy_pypi_downloads_max_min|clickpy_pypi_downloads_per_day|project, max(date) AS max_date, min(date) AS min_date|project"
)

# A unit of work is a range of the raw table's sort key: a half-open range of project, and a closed
# range of date. It is written as four fields, `-` meaning open: <lo hex> <hi hex> <from> <to>.
# Hex because project names are bytes and a unit file is TSV; a TSV read with IFS=$'\t' would
# also collapse empty fields, hence `-` rather than nothing.
cp_cond() {
    local lo="$1" hi="$2" dlo="$3" dhi="$4" c=""
    [ "$lo" = - ] || c="$c AND project >= unhex('$lo')"
    [ "$hi" = - ] || c="$c AND project < unhex('$hi')"
    [ "$dlo" = - ] || c="$c AND date >= '$dlo'"
    [ "$dhi" = - ] || c="$c AND date <= '$dhi'"
    c="${c# AND }"
    printf '%s' "${c:-1}"
}

# cp_pack <target rows> <date from> <date to>  <  "hex(project)<TAB>rows" sorted by project
# Packs projects into ranges of about <target rows>. The ranges are contiguous and cover the whole
# key space - from the open bottom to the open top, including names the counts do not mention - so
# a row of the raw table belongs to exactly one unit whatever the counts got wrong. A project
# bigger than the target gets a range of its own, [p, p || 0x00), which is exactly p, and is
# printed as BIG so the caller can split it by date.
cp_pack() {
    awk -F'\t' -v T="$1" -v D0="$2" -v D1="$3" '
        BEGIN { OFS = "\t"; lo = "-"; acc = 0 }
        $2 >= T {
            if (lo != $1) print lo, $1, D0, D1
            print "BIG", $1, D0, D1
            lo = $1 "00"; acc = 0; next
        }
        acc > 0 && acc + $2 > T { print lo, $1, D0, D1; lo = $1; acc = 0 }
        { acc += $2 }
        END { print lo, "-", D0, D1 }'
}

# cp_split_big <target rows>  <  "hex(project)<TAB>date<TAB>rows" sorted by project, date
# Splits each big project into date ranges of about <target rows>: the first open at the bottom,
# the last open at the top, so every day of the project is in one of them. The caller's date
# bounds are applied on top by the unit's own range.
cp_split_big() {
    awk -F'\t' -v T="$1" '
        BEGIN { OFS = "\t" }
        function flush_last() { if (p != "") print p, p "00", from, "-" }
        $1 != p { flush_last(); p = $1; from = "-"; acc = 0 }
        acc > 0 && acc + $3 > T { print p, p "00", from, prev; from = $2; acc = 0 }
        { acc += $3; prev = $2 }
        END { flush_last() }'
}

# The four-field unit with the caller's date bounds folded in: a split's open ends are bounded by
# the run's own range, so a populate unit never reaches past the cutoff.
cp_bound() {
    awk -F'\t' -v D0="$1" -v D1="$2" 'BEGIN { OFS = "\t" } {
        if ($3 == "-") $3 = D0; if ($4 == "-") $4 = D1; print }'
}

# cp_tables -> every table a unit writes, raw first; cp_stage <table> <id> -> its staging table
cp_tables() { echo clickpy_pypi; local a; for a in "${CP_AGGS[@]}"; do echo "${a%%|*}"; done; }
cp_stage() { printf '%s_stage_%s' "$1" "$2"; }

table_parts() { ch_query "SELECT count() FROM system.parts WHERE database = '$DB' AND table = '$1' AND active"; }

# cp_load_unit <id> <lo> <hi> <from> <to>
#
# One unit, all or nothing, in two phases separated by a mark, and the state of a unit lives in its
# staging tables rather than in a ledger written after the fact (see the memory of six datasets
# that duplicated that way):
#
#   copy:  the raw rows go into clickpy_pypi_stage_<id>, the count is checked against the source,
#          the stage is compacted, every aggregate is built from it into its own stage and checked
#          against the raw count. Then the unit is marked VERIFIED. A failure anywhere here leaves
#          nothing but staging tables, which the next attempt drops.
#   move:  each stage that still has parts is moved into its table and dropped; then the unit is
#          marked DONE. A stage that has already been moved is empty, and a MOVE of a one-part
#          partition is atomic, so a move interrupted at any point resumes without a duplicate.
#
# A unit not marked done whose range already has rows in clickpy_pypi stops the load: that is a
# lost state directory or two runs at once, and copying again would double the range.
cp_load_unit() {
    local id="$1" lo="$2" hi="$3" dlo="$4" dhi="$5"
    local done_mark="$STATE_DIR/units.done.d/$id" ok_mark="$STATE_DIR/units.verified.d/$id"
    local cond raw want got t s spec sel grp have
    mkdir -p "$STATE_DIR/units.done.d" "$STATE_DIR/units.verified.d"
    [ ! -e "$done_mark" ] || return 0
    cond="$(cp_cond "$lo" "$hi" "$dlo" "$dhi")"
    raw="$(cp_stage clickpy_pypi "$id")"

    if [ ! -e "$ok_mark" ]; then
        have="$(ch_query "SELECT count() FROM \`$DB\`.clickpy_pypi WHERE $cond")" || return 1
        [ "$have" = 0 ] || die "unit $id ($cond): clickpy_pypi already has $have rows in a range not marked done - a lost state dir or a second run; refusing to copy it again"
        for t in $(cp_tables); do ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$(cp_stage "$t" "$id")\` $DROP_LIMITS"; done

        want="$(cp_cloud --query "SELECT count() FROM \`$CLOUD_DB\`.pypi WHERE $cond")" || return 1
        [ -n "$want" ] || return 1
        if [ "$want" = 0 ]; then touch "$done_mark"; return 0; fi

        create_staging clickpy_pypi "$raw" >/dev/null
        # One insert thread squashing 1 GiB blocks: a row is ~90 bytes of Native, so about 12 M
        # rows a part and ~150 parts for a 2 B-row unit, merged into one by compact_staging.
        cp_cloud --query "SELECT * FROM \`$CLOUD_DB\`.pypi WHERE $cond FORMAT Native" \
            | ch --max_insert_threads "${CLICKPY_INSERT_THREADS:-1}" --min_insert_block_size_rows 0 \
                 --min_insert_block_size_bytes "${CLICKPY_INSERT_BLOCK_BYTES:-1073741824}" \
                 --query "INSERT INTO \`$DB\`.\`$raw\` FORMAT Native" \
            || { warn "unit $id: the copy failed"; return 1; }
        got="$(table_rows "$raw")"
        [ "$got" = "$want" ] || { warn "unit $id: copied $got rows, the source has $want"; return 1; }
        compact_staging "$raw"

        # In order where it applies: the raw stage is one part sorted by (project, date, version,
        # ...), and the GROUP BYs over it cover a prefix of that, so aggregating holds one group's
        # worth of state rather than a hash table of the unit.
        local from
        for spec in "${CP_AGGS[@]}"; do
            IFS='|' read -r t from sel grp <<<"$spec"
            [ "$from" = raw ] && from="$raw" || from="$(cp_stage "$from" "$id")"
            s="$(cp_stage "$t" "$id")"
            create_staging "$t" "$s" >/dev/null
            ch_query "INSERT INTO \`$DB\`.\`$s\` SELECT $sel FROM \`$DB\`.\`$from\` GROUP BY $grp
                      SETTINGS optimize_aggregation_in_order = 1, max_threads = 8" \
                || { warn "unit $id: building $t failed"; return 1; }
            if [ "$t" = clickpy_pypi_downloads_max_min ]; then
                have="$(ch_query "SELECT (SELECT count() FROM \`$DB\`.\`$s\`) = (SELECT uniqExact(project) FROM \`$DB\`.\`$raw\`)")"
                [ "$have" = 1 ] || { warn "unit $id: $t does not have one row per project"; return 1; }
            else
                have="$(ch_query "SELECT sum(count) FROM \`$DB\`.\`$s\`")"
                [ "$have" = "$got" ] || { warn "unit $id: $t sums to $have, the raw rows are $got"; return 1; }
            fi
        done
        # Compacted after all are built, because the later ones read the earlier ones' stages.
        for spec in "${CP_AGGS[@]}"; do compact_staging "$(cp_stage "${spec%%|*}" "$id")"; done
        touch "$ok_mark"
    fi

    # Aggregates first and the raw rows last, so that while a unit is half moved the aggregates
    # are what is ahead, never the table they are checked against.
    for t in $(cp_tables | tail -n +2) clickpy_pypi; do
        s="$(cp_stage "$t" "$id")"
        table_exists "$s" || continue
        if [ "$(table_parts "$s")" != 0 ]; then
            append_from_staging "$t" "$s"
        else
            ch_query "DROP TABLE \`$DB\`.\`$s\`"
        fi
    done
    touch "$done_mark"
    rm -f "$ok_mark"
}

# cp_load_unit_retrying <id> <lo> <hi> <from> <to>
# The source kills reads when the service as a whole runs out of memory, whoever caused it, so a
# failed unit is tried again a few times before the run gives up on it.
cp_load_unit_retrying() {
    local n
    for n in 1 2 3 4; do
        cp_load_unit "$@" && return 0
        warn "unit $1: attempt $n failed; retrying in $(( n * 120 )) s"
        sleep $(( n * 120 ))
    done
    return 1
}

# cp_run_units <units file> <parallel> <prefix> -> loads every unit in the file, the id of a unit
# being <prefix><line number>; returns non-zero if any is not done at the end. The file must never
# change once a unit of it has run - ids are positions.
cp_run_units() {
    local f="$1" par="$2" prefix="$3" i lo hi dlo dhi n_total n_done lines=()
    mapfile -t lines < "$f"
    n_total=${#lines[@]}
    for (( i = 1; i <= n_total; i++ )); do
        [ ! -e "$STATE_DIR/units.done.d/$prefix$i" ] || continue
        IFS=$'\t' read -r lo hi dlo dhi <<<"${lines[i-1]}"
        while [ "$(jobs -rp | wc -l)" -ge "$par" ]; do wait -n || true; done
        ( cp_load_unit_retrying "$prefix$i" "$lo" "$hi" "$dlo" "$dhi" \
            && log "unit $prefix$i/$n_total done: $(cp_cond "$lo" "$hi" "$dlo" "$dhi" | cut -c1-160)" \
            || warn "unit $prefix$i: gave up after four attempts" ) </dev/null &
    done
    wait
    n_done=0
    for (( i = 1; i <= n_total; i++ )); do [ ! -e "$STATE_DIR/units.done.d/$prefix$i" ] || n_done=$((n_done + 1)); done
    [ "$n_done" = "$n_total" ] || { warn "$n_done of $n_total units of $prefix done"; return 1; }
}

# cp_refresh_small: the tables that are not downloads, replaced whole. ClickPy itself reloads
# `projects` from BigQuery every day and swaps it in with EXCHANGE TABLES, so a count taken before
# a copy can belong to the table that was swapped out during it; the count is taken after, and a
# mismatch is one retry.
cp_refresh_small() {
    local t src want got try
    for t in projects countries; do
        for try in 1 2; do
            src="clickpy_$t"
            create_staging "$src" >/dev/null
            cp_cloud --query "SELECT * FROM \`$CLOUD_DB\`.\`$t\` FORMAT Native" \
                | ch --query "INSERT INTO \`$DB\`.\`${src}_staging\` FORMAT Native" || die "copying $t failed"
            want="$(cp_cloud --query "SELECT count() FROM \`$CLOUD_DB\`.\`$t\`")" || die "counting $t at the source failed"
            got="$(table_rows "${src}_staging")"
            [ "$got" = "$want" ] && break
            warn "$t: copied $got rows, the source now has $want; once more"
        done
        [ "$got" = "$want" ] || die "$t: copied $got rows, the source has $want"
        replace_from_staging "$src"
        log "$src: $(printf "%'d" "$got") rows"
    done

    # ClickPy's own expression, per upload; the most recent upload that has a GitHub URL wins. The
    # project is the PEP 503 normalised name - lower case, runs of -_. as one - because that is
    # what clickpy_pypi.project holds and the uploaded name is not: 111,538 of 831,166 distinct
    # names in projects have a capital, an underscore or a dot, and none of the 2.47 M download
    # names do. ClickPy keys this table on the uploaded name, so its join misses those.
    create_staging clickpy_project_to_repo_name >/dev/null
    ch_query "INSERT INTO \`$DB\`.clickpy_project_to_repo_name_staging
        SELECT project, argMax(repo, upload_time) FROM (
            SELECT lower(replaceRegexpAll(name, '[-_.]+', '-')) AS project, upload_time,
                   regexpExtract(arrayFilter(l -> (l LIKE '%https://github.com/%'), arrayConcat(project_urls, [home_page]))[1],
                                 '.*https://github\\\\.com/([^/]+/[^/]+)') AS repo
            FROM \`$DB\`.clickpy_projects
            WHERE length(arrayFilter(l -> (l LIKE '%https://github.com/%'), arrayConcat(project_urls, [home_page]))) >= 1)
        GROUP BY project" || die "building clickpy_project_to_repo_name failed"
    replace_from_staging clickpy_project_to_repo_name
    log "clickpy_project_to_repo_name: $(printf "%'d" "$(table_rows clickpy_project_to_repo_name)") rows"
}
