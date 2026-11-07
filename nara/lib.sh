# NARA: the catalogue of the United States National Archives.
#
# https://registry.opendata.aws/nara-national-archives-catalog/ - works of the US government,
# public domain. The bucket is public and listable, so nothing is downloaded: ClickHouse reads
# the JSONL straight out of S3 with NOSIGN and the flattening happens on the way in.
#
# 366,961 objects and 949 GB of deeply nested JSON under descriptions/, which is a finding aid
# rather than the records themselves. Flattened it is a few tens of GB.
#
# The unit of work is a prefix - one record group or one named collection, a few hundred to a
# few thousand files - because that is the granularity the bucket is organised at and it is
# small enough that a failure costs minutes. The ledger is nara_prefixes.

NARA_BUCKET="${NARA_BUCKET:-nara-national-archives-catalog}"
NARA_HTTP="${NARA_HTTP:-https://nara-national-archives-catalog.s3.amazonaws.com}"

# nara_prefixes_all -> every record-group and collection prefix, e.g. rg_18, coll_Wattenberg.
nara_prefixes_all() {
    local sub
    for sub in record-groups collections; do
        aws s3 ls --no-sign-request "s3://$NARA_BUCKET/descriptions/$sub/" 2>/dev/null \
            | sed -nE 's#^ +PRE (.+)/$#'"$sub"'/\1#p'
    done | sort
}

# nara_pending -> the prefixes not yet in the ledger.
nara_pending() {
    comm -23 <(nara_prefixes_all) \
             <(ch_query "SELECT prefix FROM \`$DB\`.nara_prefixes FINAL ORDER BY prefix FORMAT TSV" | sed '/^$/d' | sort)
}

# nara_one <prefix>  e.g. record-groups/rg_18
#
# One INSERT over a glob, so ClickHouse does the listing, the fetching and the JSON parsing
# itself and nothing lands on this disk. A prefix with no objects is recorded anyway, so it
# is not retried for ever.
nara_one() {
    local prefix="$1" name n
    name="${prefix##*/}"
    if ! ch_query "INSERT INTO \`$DB\`.nara_descriptions
                   $(cat "$DATASET_DIR/select/nara_descriptions.sql")" \
            --param_url "$NARA_HTTP/descriptions/$prefix/*.jsonl" \
            --param_source "$name" \
            --max_insert_block_size 65536 --max_download_threads 4 \
            --input_format_allow_errors_ratio 0.001 2>&1 | tail -3 >&2; then
        warn "$name: the load failed"; return 1
    fi
    n="$(ch_query "SELECT count() FROM \`$DB\`.nara_descriptions WHERE source_prefix = '$name'")"
    ch_query "INSERT INTO \`$DB\`.nara_prefixes (prefix, descriptions) VALUES ('$prefix', ${n:-0})"
    log "$name: $(printf "%'d" "${n:-0}") descriptions"
}

# nara_backfill [<limit>] - every pending prefix, NARA_JOBS at a time.
#
# The work is all on the server - it is doing the S3 reads - so the parallelism here is about
# keeping its download threads busy rather than this shell.
nara_backfill() {
    local limit="${1:-0}" list
    list="$WORK_DIR/pending.txt"; mkdir -p "$WORK_DIR"
    nara_pending > "$list"
    [ "$limit" -gt 0 ] && { head -n "$limit" "$list" > "$list.cut" || true; mv "$list.cut" "$list"; }
    log "$(grep -c . "$list" || echo 0) prefix(es) to load, ${NARA_JOBS:-3} at a time"
    [ -s "$list" ] || return 0
    export DATASETS_NO_LOCK=1
    xargs -P "${NARA_JOBS:-3}" -L1 "$DATASET_DIR/populate/run.sh" --prefix < "$list" || true
    log "done: $(table_rows nara_descriptions) descriptions"
}
