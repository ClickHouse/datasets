# TextBench: fifty billion synthetic OpenTelemetry log lines, full-text indexed.
#
# The source is 50 Parquet files of a billion rows each in a public, unsigned S3 bucket in
# eu-west-3, about 41 GB apiece and 2.05 TB in total. Nothing is staged locally: each file is read
# straight out of S3 by the server and written to the dataset's own disk, so the load needs no
# scratch space beyond what ClickHouse uses for merges.
#
# ONE FILE IS ONE UNIT, and the ledger records it when it lands. That matters more here than
# anywhere else in this collection: a run of this size will be interrupted, and restarting two
# terabytes from the beginning is not an option.
#
# THE BENCHMARK'S OWN CREATE STATEMENT IS NOT QUITE THE PARQUET. It omits TimestampTime, which is
# in every file. The columns are named explicitly below rather than relying on SELECT *, so a
# change at either end is a loud error instead of a silent column shift.

TB_BASE="${TB_BASE:-https://public-pme.s3.eu-west-3.amazonaws.com/text_bench}"
TB_PARTS="${TB_PARTS:-50}"             # how many of the 50 to load, from part_000 up
TB_COLS="Timestamp, TimestampTime, TraceId, SpanId, TraceFlags, SeverityText, SeverityNumber,
         ServiceName, Body, ResourceSchemaUrl, ResourceAttributes, ScopeSchemaUrl, ScopeName,
         ScopeVersion, ScopeAttributes, LogAttributes"

# tb_done <part> - already imported?
tb_done() {
    [ "$(ch_query "SELECT count() FROM \`$DB\`.textbench_files FINAL WHERE part = '$1'" 2>/dev/null || echo 0)" != 0 ]
}

# tb_bytes <part> - what the server will serve, without downloading it.
tb_bytes() {
    # The header is `content-range: bytes 0-0/40991166725`, so the total is the THIRD field
    # after the slash, not the second - the second is the literal word "bytes".
    curl -sS -m 60 -o /dev/null -D - -r 0-0 "$TB_BASE/$1" 2>/dev/null \
        | awk 'tolower($1) ~ /^content-range:/ {sub(".*/", "", $3); gsub("\r", "", $3); print $3}'
}

# tb_import <part> - one billion rows.
#
# The insert is server-side: ClickHouse reads the Parquet from S3 itself. max_insert_threads is
# held down because every thread builds its own text index over its share of the bodies, and the
# index is the memory-hungry part of this load, not the columns.
tb_import() {
    local part="$1" qid rows bytes span
    tb_done "$part" && return 0
    qid="tb-${part%.parquet}-$(date -u +%s)"
    bytes="$(tb_bytes "$part")"
    log "$part: importing (${bytes:-?} bytes of Parquet)"
    if ! ch --query_id "$qid" \
            --max_insert_threads 8 --max_threads 8 \
            --max_memory_usage 60000000000 \
            --min_insert_block_size_rows 1048576 \
            --query "INSERT INTO \`$DB\`.textbench ($TB_COLS)
                     SELECT $TB_COLS FROM s3('$TB_BASE/$part', NOSIGN, Parquet)"; then
        warn "$part: the insert failed"
        drop_parts_of textbench "$qid"
        return 1
    fi
    rows="$(inserted_rows "$qid")"
    if [ "${rows:-0}" = 0 ]; then
        warn "$part: produced no rows"
        drop_parts_of textbench "$qid"
        return 1
    fi
    # A billion rows a file is the benchmark's own statement of what each one holds; a file that
    # arrives short is a truncated read, not a small file.
    if [ "${rows:-0}" -lt 999000000 ]; then
        warn "$part: only $(printf "%'d" "${rows:-0}") rows, expected about a billion"
        drop_parts_of textbench "$qid"
        return 1
    fi
    span="$(ch_query "SELECT concat(toString(min(TimestampTime)), '|', toString(max(TimestampTime)))
                      FROM \`$DB\`.textbench" 2>/dev/null)"
    # Guarded, and numeric-checked. A ledger write that fails silently is worse than a failed
    # import: the rows are in the table, nothing records it, and the next run loads them again.
    case "${bytes:-}" in ''|*[!0-9]*) bytes=0 ;; esac
    if ! ch_query "INSERT INTO \`$DB\`.textbench_files (part, rows, bytes, first_time, last_time, loaded_at)
              VALUES ('$part', ${rows:-0}, ${bytes:-0},
                      toDateTime64('${span%%|*}', 3), toDateTime64('${span##*|}', 3), now())" >/dev/null; then
        warn "$part: loaded $(printf "%'d" "${rows:-0}") rows but the ledger write FAILED - it will be re-imported"
        return 1
    fi
    log "$part: $(printf "%'d" "${rows:-0}") rows"
}

# tb_parts - the files to load, in order.
tb_parts() {
    local i
    for i in $(seq 0 $((TB_PARTS - 1))); do printf 'part_%03d.parquet\n' "$i"; done
}
