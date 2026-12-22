#!/usr/bin/env bash
# Loading published connectomes (microns, h01, flywire, flyem): pinned, immutable files in public buckets
# and on Zenodo, each of which becomes one table.
#
#     cx_load <table> <expected rows> "<SELECT for clickhouse local>" [clickhouse local options]
#
# loads the table through a staging table, checks the row count against the expected one and swaps it in.
# The expected count is a number measured from the source independently of the insert (an Arrow footer, a
# line count) and written into the loader, because the files never change: a new release is a new path.
# A table that already holds exactly that many rows is skipped, so a failed populate is simply run again.
#
# THE SOURCE IS PARSED HERE, NOT ON THE WRITER. clickhouse-local reads the bucket, converts, and
# streams Native; the writer's memory is shared by every load on it, and an Arrow file with 40 columns
# does not need to be its problem.
#
# FEATHER FILES ARE DOWNLOADED FIRST. ClickHouse can read one from s3(), but working out the columns of an
# Arrow file reads the header of every record batch, one range request each: for the 4,759 batches of
# the male CNS synapses that took over four minutes, before the first row, every time. On a local
# disk it is instant. CSV, JSON and Avro are streamed from the bucket.

# Blocks of under 768 MiB, so that every inserted part is below the 1 GiB packed-part threshold, and
# two insert threads: a load runs beside everybody else's.
CX_INSERT_ARGS=(--max_insert_threads 2 --min_insert_block_size_rows 0 --min_insert_block_size_bytes 536870912
                --max_memory_usage 12000000000)

# cx_gcs <bucket/path> <format> [structure]   an s3() call for a public Google Cloud Storage object
cx_gcs() { printf "s3('https://storage.googleapis.com/%s', NOSIGN, '%s'%s)" "$1" "$2" "${3:+, '$3'}"; }

# cx_fetch <url> <name> [connections]   downloads into $WORK_DIR, resumable, and checks the size
cx_fetch() {
    local url="$1" f="$WORK_DIR/$2" want
    want="$(curl -fsSIL --retry 5 "$url" | tr -d '\r' | sed -n -E 's/^[Cc]ontent-[Ll]ength: *([0-9]+)$/\1/p' | tail -n1)"
    [ -n "$want" ] || die "$2: the server does not say how large it is"
    if [ -f "$f" ] && [ ! -e "$f.aria2" ] && [ "$(stat -c %s "$f")" = "$want" ]; then return 0; fi
    aria2c -q -c -x "${3:-8}" -s "${3:-8}" -k 16M --max-tries=20 --retry-wait=10 --file-allocation=none --auto-file-renaming=false --allow-overwrite=true \
        -d "$WORK_DIR" -o "$2" "$url" || die "$2: the download failed; run it again to resume"
    [ "$(stat -c %s "$f")" = "$want" ] || die "$2: downloaded $(stat -c %s "$f") bytes of $want"
}
# cx_arrow <bucket/path>   a downloaded Feather file as a table; cx_fetch_gcs it first
cx_fetch_gcs() { local f; for f in "$@"; do cx_fetch "https://storage.googleapis.com/$f" "$(basename "$f")"; done; }
cx_arrow() { printf "file('%s/%s', Arrow)" "$WORK_DIR" "$(basename "$1")"; }

# cx_pack <table>: the writer's packed-parts default does not reach tables created since its last restart.
cx_pack() { ch_query "ALTER TABLE \`$DB\`.\`$1\` MODIFY SETTING min_bytes_for_full_part_storage = 1073741824"; }

# cx_insert <table> "<SELECT>" [options]: refuses a query whose column names the table does not have.
# Native matches by name, and a column with an unknown name is dropped without a word.
cx_insert() {
    local t="$1" q="$2"; shift 2
    local unknown
    ch_query "SELECT name FROM system.columns WHERE database = '$DB' AND table = '$t' ORDER BY name" > "$WORK_DIR/$t.have"
    ch_local "$@" --query "DESCRIBE TABLE ($q) FORMAT TSV" </dev/null | cut -f1 | sort > "$WORK_DIR/$t.gives" || return 1
    unknown="$(LC_ALL=C comm -3 <(LC_ALL=C sort "$WORK_DIR/$t.have") <(LC_ALL=C sort "$WORK_DIR/$t.gives") | tr -d '\t' | paste -sd' ')"
    [ -z "$unknown" ] || { warn "$t: the query and the table disagree about columns: $unknown"; return 1; }
    CH_INSERT_ARGS=("${CX_INSERT_ARGS[@]}")
    ch_insert_local "$t" "$q" "$@"
}

cx_load() {
    local t="$1" want="$2" q="$3" s n; shift 3
    if [ -n "${CX_ONLY:-}" ] && ! grep -qw -- "$t" <<<"$CX_ONLY"; then return 0; fi   # smoke tests only
    n="$(table_rows "$t")"
    if [ "$n" = "$want" ] && [ "${CX_FORCE:-0}" != 1 ]; then log "$t: already loaded, $n rows"; return 0; fi
    cx_pack "$t"
    s="$(create_staging "$t")"
    log "$t: loading $want rows"
    cx_insert "$s" "$q" "$@" || die "$t: the load failed"
    n="$(table_rows "$s")"
    [ "$n" = "$want" ] || die "$t: staged $n rows, the source has $want"
    replace_from_staging "$t" "$s"
    log "$t: $n rows"
}
