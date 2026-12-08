# SearchBench: the TextBench corpus - fifty billion synthetic OpenTelemetry log lines - in the
# shape SearchBench's ClickHouse adapter creates, with a phrase-capable, PFOR-compressed index.
#
# The source is 50 Parquet files of a billion rows each in a public, unsigned S3 bucket in
# eu-west-3, about 41 GB apiece and 2.05 TB in total. Nothing is staged locally: the server reads
# each file straight out of S3 and writes it to the dataset's own disk.
#
# One file is one unit, recorded in the ledger once it lands, so an interrupted run resumes at the
# file it reached. This is textbench/lib.sh with the benchmark's column list. `textbench` keeps
# TimestampTime and nanoseconds; SearchBench drops the first and truncates the second.

SB_BASE="${SB_BASE:-https://public-pme.s3.eu-west-3.amazonaws.com/text_bench}"
SB_PARTS="${SB_PARTS:-50}"             # how many of the 50 to load, from part_000 up (smoke tests only)
SB_COLS="Timestamp, TraceId, SpanId, TraceFlags, SeverityText, SeverityNumber,
         ServiceName, Body, ResourceSchemaUrl, ResourceAttributes, ScopeSchemaUrl, ScopeName,
         ScopeVersion, ScopeAttributes, LogAttributes"

# sb_done <part> - already imported?
sb_done() {
    [ "$(ch_query "SELECT count() FROM \`$DB\`.searchbench_files FINAL WHERE part = '$1'" 2>/dev/null || echo 0)" != 0 ]
}

# sb_bytes <part> - what the server will serve, without downloading it.
sb_bytes() {
    # `content-range: bytes 0-0/40991166725` - the total is after the slash in the third field.
    curl -sS -m 60 -o /dev/null -D - -r 0-0 "$SB_BASE/$1" 2>/dev/null \
        | awk 'tolower($1) ~ /^content-range:/ {sub(".*/", "", $3); gsub("\r", "", $3); print $3}'
}

# sb_import <part> - one billion rows.
#
# max_insert_threads is held down because every thread builds its own text index over its share of
# the bodies, and with positions stored the index is a larger share of this load than of
# textbench's. 1 M-row blocks keep the inserted parts under the 1 GiB packed-part threshold.
sb_import() {
    local part="$1" qid rows bytes span
    sb_done "$part" && return 0
    qid="sb-${part%.parquet}-$(date -u +%s)"
    bytes="$(sb_bytes "$part")"
    log "$part: importing (${bytes:-?} bytes of Parquet)"
    # The source Timestamp is DateTime64(9); truncating it to DateTime is the benchmark's own cast
    # (its load relies on the implicit one at insert). It is written out here so it is visible.
    if ! ch --query_id "$qid" \
            --max_insert_threads 8 --max_threads 8 \
            --max_memory_usage 60000000000 \
            --min_insert_block_size_rows 1048576 \
            --query "INSERT INTO \`$DB\`.searchbench ($SB_COLS)
                     SELECT toDateTime(Timestamp) AS Timestamp, ${SB_COLS#Timestamp, }
                     FROM s3('$SB_BASE/$part', NOSIGN, Parquet)"; then
        warn "$part: the insert failed"
        drop_parts_of searchbench "$qid"
        return 1
    fi
    rows="$(inserted_rows "$qid")"
    if [ "${rows:-0}" = 0 ]; then
        warn "$part: produced no rows"
        drop_parts_of searchbench "$qid"
        return 1
    fi
    # Each file holds a billion rows; a short one is a truncated read, not a small file.
    if [ "${rows:-0}" -lt 999000000 ]; then
        warn "$part: only $(printf "%'d" "${rows:-0}") rows, expected about a billion"
        drop_parts_of searchbench "$qid"
        return 1
    fi
    span="$(ch_query "SELECT concat(toString(min(Timestamp)), '|', toString(max(Timestamp)))
                      FROM \`$DB\`.searchbench" 2>/dev/null)"
    case "${bytes:-}" in ''|*[!0-9]*) bytes=0 ;; esac
    # Guarded: rows in the table with no ledger row would be imported again by the next run.
    if ! ch_query "INSERT INTO \`$DB\`.searchbench_files (part, rows, bytes, first_time, last_time, loaded_at)
              VALUES ('$part', ${rows:-0}, ${bytes:-0},
                      toDateTime('${span%%|*}'), toDateTime('${span##*|}'), now())" >/dev/null; then
        warn "$part: loaded $(printf "%'d" "${rows:-0}") rows but the ledger write FAILED - it will be re-imported"
        return 1
    fi
    log "$part: $(printf "%'d" "${rows:-0}") rows"
}

# sb_parts - the files to load, in order.
sb_parts() {
    local i
    for i in $(seq 0 $((SB_PARTS - 1))); do printf 'part_%03d.parquet\n' "$i"; done
}
