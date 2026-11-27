#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 48h
# Loads the Criteo 1 TB click logs from Criteo's own Hugging Face repository, one day at a time.
#
# The original download (storage.googleapis.com/criteo-cail-datasets/day_N.gz) answers 403 since
# its billing account was closed. criteo/CriteoClickLogs on Hugging Face is the same 24 days,
# republished by Criteo as Snappy Parquet with the real dates (2015-02-15 .. 2015-03-10) in a
# `day=` directory per day, ~250 files each, 276 GB in all.
#
# Each day goes into a staging table of its own and is checked against the row counts in the
# Parquet footers before append_from_staging moves it in, so a day is either all there or absent,
# and "is the day in the table" is the whole resume logic.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
ensure_prereqs clickhouse
create_tables
REPO="https://huggingface.co/datasets/criteo/CriteoClickLogs"
API="https://huggingface.co/api/datasets/criteo/CriteoClickLogs/tree/main/data"
HF=(--max_http_get_redirects 10 --enable_url_encoding 0 --use_hive_partitioning 0 --max_query_size 16777216)
INTS="$(for i in $(seq 1 13); do printf 'integer_feature_%d AS int%d, ' "$i" "$i"; done | sed 's/, $//')"
# Eight hex characters, read as one big-endian number so that hex(icat) is the source's string. The
# throwIf is there because reinterpret on a shorter string pads in silence; it has never fired.
CATS="$(for i in $(seq 1 26); do
    c="categorical_feature_$i"
    printf "CAST(reinterpretAsUInt32(reverse(unhex($c))) + throwIf(ifNull(length($c), 8) != 8 OR NOT match(ifNull($c, '00000000'), '^[0-9a-f]{8}\$'), 'not an eight-hex-char hash in $c'), 'Nullable(UInt32)') AS icat$i,\n"
done | sed '$ s/,$//')"

# criteo_resolve <resolve url> -> the signed CDN URL it redirects to. Waits out a 429.
criteo_resolve() {
    local h code loc wait tries=0
    while :; do
        h="$(curl -sS -I --max-time 60 "$1" | tr -d '\r')" || h=""
        code="$(awk 'NR == 1 {print $2}' <<<"$h")"
        loc="$(sed -n 's/^[Ll]ocation: //p' <<<"$h")"
        if [ "$code" = 302 ] && [[ "$loc" == https://* ]] && [[ "$loc" != *,* ]]; then
            echo "$loc"; return 0
        fi
        tries=$((tries + 1))
        [ "$tries" -lt 20 ] || { warn "cannot resolve $1: HTTP ${code:-none}"; return 1; }
        wait="$(sed -n 's/^[Rr]etry-[Aa]fter: //p' <<<"$h")"
        sleep "$(( ${wait:-30} + 5 ))"
    done
}

# ch_file_query "SQL" [client options]: ch_query through a file. A day's 250 signed URLs are about
# 250 KB of query, and one command-line argument is limited to 128 KB ("Argument list too long").
ch_file_query() {
    local q="$1"; shift
    mkdir -p "$WORK_DIR"
    printf '%s\n' "$q" > "$WORK_DIR/query.sql"
    ch "$@" --queries-file "$WORK_DIR/query.sql" </dev/null
}

# The day directories, from the repository tree rather than a hard-coded range.
DAYS="$(curl -fsS --retry 5 "$API" | ch_local --input-format JSONEachRow --structure 'path String, type String' \
          --query "SELECT extract(path, 'day=(\\d{4}-\\d{2}-\\d{2})') FROM table WHERE type = 'directory' ORDER BY 1")"
[ "$(wc -w <<<"$DAYS")" = 24 ] || die "expected 24 day directories, got: $DAYS"

for d in $DAYS; do
    if [ "$(ch_query "SELECT count() FROM \`$DB\`.criteo WHERE date = '$d'" --use_query_condition_cache 0)" != 0 ]; then
        log "$d already loaded"; continue
    fi
    files="$(curl -fsS --retry 5 "$API/day=$d" | ch_local --input-format JSONEachRow --structure 'path String, type String' \
               --query "SELECT path FROM table WHERE type = 'file' AND endsWith(path, '.parquet') ORDER BY 1")"
    n="$(wc -l <<<"$files")"
    [ "$n" -gt 100 ] || die "$d: only $n Parquet files listed"
    # One url() over all of the day's files, as a {a,b,...} alternation, so the server reads them in parallel.
    # Hugging Face's /resolve/ endpoint allows an anonymous IP 3,000 requests per fixed 5-minute
    # window (the `ratelimit-policy` header) and answers 429 after that. Every range request
    # ClickHouse makes into a Parquet file would be one of them. So each file is resolved once,
    # here, to the signed CDN URL it redirects to (us.aws.cdn.hf.co, valid for an hour, not
    # counted), and ClickHouse reads those. A failed attempt leaves only its own staging table,
    # which the next attempt replaces.
    s="criteo_staging_${d//-/}" ok=0
    for attempt in $(seq 1 "${CRITEO_TRIES:-6}"); do
        if url="{$(while read -r f; do criteo_resolve "$REPO/resolve/main/$f" || exit 1; done <<<"$files" | paste -sd,)}" &&
           [ "$(tr ',' '\n' <<<"$url" | grep -c '^{\?https://')" = "$n" ] &&
           expected="$(ch_file_query "SELECT sum(num_rows) FROM url('$url', ParquetMetadata)" "${HF[@]}")" &&
           log "$d: $n files, $expected rows (attempt $attempt)" &&
           create_staging criteo "$s" >/dev/null &&
           ch_file_query "INSERT INTO \`$DB\`.\`$s\`
               SELECT toDate('$d') AS date, CAST(label, 'UInt8') AS clicked, $INTS,
                      $CATS
               FROM url('$url', Parquet)" "${HF[@]}" --max_insert_threads 8 --max_execution_time 0; then
            ok=1; break
        fi
        warn "$d: attempt $attempt failed; waiting 10 minutes"
        sleep 600
    done
    [ "$ok" = 1 ] || die "$d: failed ${CRITEO_TRIES:-6} times"
    got="$(table_rows "$s")"
    [ "$got" = "$expected" ] || die "$d: staged $got rows, the Parquet footers say $expected; $s left for inspection"
    append_from_staging criteo "$s"
    log "$d: $got rows appended"
done
log "done: $(table_rows criteo) rows"
