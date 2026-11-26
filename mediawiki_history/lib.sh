# MediaWiki History dumps: https://dumps.wikimedia.org/other/mediawiki_history/
# A snapshot (YYYY-MM) is a complete rebuild of all history since 2001; only the last two are kept,
# and every one of them supersedes the previous one, so the table is rebuilt rather than extended.
MWH_BASE="https://dumps.wikimedia.org/other/mediawiki_history"

# The 78 tab-separated fields of a dump file, read as String and cast in mwh_select: the files have no
# header, an absent value is an empty field rather than \N, and the array fields are bare comma
# separated lists (the upstream documentation describes an array(...) wrapper that the data does not use).
# The format is TSVRaw, not TSV: the dump does not escape anything, so an edit comment ending in a
# backslash would otherwise escape the tab after it and swallow the next field.
MWH_STRUCT="c1 String, c2 String, c3 String, c4 String, c5 String, c6 String, c7 String, c8 String, c9 String, c10 String, c11 String, c12 String, c13 String, c14 String, c15 String, c16 String, c17 String, c18 String, c19 String, c20 String, c21 String, c22 String, c23 String, c24 String, c25 String, c26 String, c27 String, c28 String, c29 String, c30 String, c31 String, c32 String, c33 String, c34 String, c35 String, c36 String, c37 String, c38 String, c39 String, c40 String, c41 String, c42 String, c43 String, c44 String, c45 String, c46 String, c47 String, c48 String, c49 String, c50 String, c51 String, c52 String, c53 String, c54 String, c55 String, c56 String, c57 String, c58 String, c59 String, c60 String, c61 String, c62 String, c63 String, c64 String, c65 String, c66 String, c67 String, c68 String, c69 String, c70 String, c71 String, c72 String, c73 String, c74 String, c75 String, c76 String, c77 String, c78 String"

# mwh_select <table function>   -> the SELECT that turns one dump file into mediawiki_history rows
mwh_select() {
    cat <<SQL
SELECT
    c1 AS wiki_db,
        toInt64OrZero(c2) AS event_log_id,
        c3 AS event_entity,
        c4 AS event_type,
        parseDateTimeBestEffortOrZero(c5) AS event_timestamp,
        c6 AS event_comment,
        toInt64OrZero(c7) AS event_user_id,
        toInt64OrZero(c8) AS event_user_central_id,
        c9 AS event_user_text_historical,
        c10 AS event_user_text,
        if(c11 = '', [], splitByChar(',', c11)) AS event_user_blocks_historical,
        if(c12 = '', [], splitByChar(',', c12)) AS event_user_blocks,
        if(c13 = '', [], splitByChar(',', c13)) AS event_user_groups_historical,
        if(c14 = '', [], splitByChar(',', c14)) AS event_user_groups,
        if(c15 = '', [], splitByChar(',', c15)) AS event_user_is_bot_by_historical,
        if(c16 = '', [], splitByChar(',', c16)) AS event_user_is_bot_by,
        c17 = 'true' AS event_user_is_created_by_self,
        c18 = 'true' AS event_user_is_created_by_system,
        c19 = 'true' AS event_user_is_created_by_peer,
        c20 = 'true' AS event_user_is_anonymous,
        c21 = 'true' AS event_user_is_temporary,
        c22 = 'true' AS event_user_is_permanent,
        c23 = 'true' AS event_user_is_cross_wiki,
        parseDateTimeBestEffortOrZero(c24) AS event_user_registration_timestamp,
        parseDateTimeBestEffortOrZero(c25) AS event_user_creation_timestamp,
        parseDateTimeBestEffortOrZero(c26) AS event_user_first_edit_timestamp,
        toInt64OrZero(c27) AS event_user_revision_count,
        toInt64OrZero(c28) AS event_user_seconds_since_previous_revision,
        toInt64OrZero(c29) AS page_id,
        c30 AS page_artificial_id,
        c31 AS page_title_historical,
        c32 AS page_title,
        toInt32OrZero(c33) AS page_namespace_historical,
        c34 = 'true' AS page_namespace_is_content_historical,
        toInt32OrZero(c35) AS page_namespace,
        c36 = 'true' AS page_namespace_is_content,
        c37 = 'true' AS page_is_redirect,
        c38 = 'true' AS page_is_deleted,
        parseDateTimeBestEffortOrZero(c39) AS page_creation_timestamp,
        parseDateTimeBestEffortOrZero(c40) AS page_first_edit_timestamp,
        toInt64OrZero(c41) AS page_revision_count,
        toInt64OrZero(c42) AS page_seconds_since_previous_revision,
        toInt64OrZero(c43) AS user_id,
        toInt64OrZero(c44) AS user_central_id,
        c45 AS user_text_historical,
        c46 AS user_text,
        if(c47 = '', [], splitByChar(',', c47)) AS user_blocks_historical,
        if(c48 = '', [], splitByChar(',', c48)) AS user_blocks,
        if(c49 = '', [], splitByChar(',', c49)) AS user_groups_historical,
        if(c50 = '', [], splitByChar(',', c50)) AS user_groups,
        if(c51 = '', [], splitByChar(',', c51)) AS user_is_bot_by_historical,
        if(c52 = '', [], splitByChar(',', c52)) AS user_is_bot_by,
        c53 = 'true' AS user_is_created_by_self,
        c54 = 'true' AS user_is_created_by_system,
        c55 = 'true' AS user_is_created_by_peer,
        c56 = 'true' AS user_is_anonymous,
        c57 = 'true' AS user_is_temporary,
        c58 = 'true' AS user_is_permanent,
        parseDateTimeBestEffortOrZero(c59) AS user_registration_timestamp,
        parseDateTimeBestEffortOrZero(c60) AS user_creation_timestamp,
        parseDateTimeBestEffortOrZero(c61) AS user_first_edit_timestamp,
        toInt64OrZero(c62) AS revision_id,
        toInt64OrZero(c63) AS revision_parent_id,
        c64 = 'true' AS revision_minor_edit,
        if(c65 = '', [], splitByChar(',', c65)) AS revision_deleted_parts,
        c66 = 'true' AS revision_deleted_parts_are_suppressed,
        toInt64OrZero(c67) AS revision_text_bytes,
        toInt64OrZero(c68) AS revision_text_bytes_diff,
        c69 AS revision_content_model,
        c70 AS revision_content_format,
        c71 = 'true' AS revision_is_deleted_by_page_deletion,
        parseDateTimeBestEffortOrZero(c72) AS revision_deleted_by_page_deletion_timestamp,
        c73 = 'true' AS revision_is_identity_reverted,
        toInt64OrZero(c74) AS revision_first_identity_reverting_revision_id,
        toInt64OrZero(c75) AS revision_seconds_to_identity_revert,
        c76 = 'true' AS revision_is_identity_revert,
        c77 = 'true' AS revision_is_from_before_page_creation,
        if(c78 = '', [], splitByChar(',', c78)) AS revision_tags,
    '$MWH_SNAPSHOT' AS snapshot
FROM $1
SQL
}

# mwh_latest_snapshot -> the newest YYYY-MM snapshot published
mwh_latest_snapshot() {
    curl -fsS --max-time 120 "$MWH_BASE/" | grep -oE '20[0-9]{2}-[0-9]{2}/' | tr -d '/' | sort | tail -n1
}

# mwh_list_wiki <snapshot> <wiki>  -> TSV: wiki, time_range, file, bytes
# The index pages use CRLF, so the carriage return has to go before the size is a number.
mwh_list_wiki() {
    local snap="$1" wiki="$2"
    curl -fsS --max-time 180 --retry 10 --retry-delay 5 --retry-all-errors "$MWH_BASE/$snap/$wiki/" \
        | tr -d '\r' | sed -E 's/<[^>]*>//g' \
        | awk -v w="$wiki" -v s="$snap" '/\.tsv\.bz2/ {
              name = $1; size = $NF;
              tr = name; sub("^" s "\\." w "\\.", "", tr); sub("\\.tsv\\.bz2$", "", tr);
              printf "%s\t%s\t%s\t%s\n", w, tr, name, size }'
}
export -f mwh_list_wiki
export MWH_BASE

# mwh_file_list <snapshot> -> TSV of every file of the snapshot, cached in the work directory.
# There are about a thousand wikis, so the per-wiki listings are fetched in parallel.
mwh_file_list() {
    local snap="$1" missing pass
    local out="$WORK_DIR/files-$snap.tsv" wikis="$WORK_DIR/wikis-$snap.txt"
    if [ ! -s "$out" ]; then
        log "listing the $snap snapshot"
        curl -fsS --max-time 300 --retry 10 --retry-delay 5 --retry-all-errors "$MWH_BASE/$snap/" \
            | tr -d '\r' | grep -oE 'href="[a-z0-9_-]+/"' | sed -E 's|href="([^"]+)/"|\1|' | sort -u > "$wikis"
        [ -s "$wikis" ] || die "no wikis found in the $snap snapshot"
        # Four at a time: the server answers 429 when a thousand listings arrive at once, and a wiki
        # whose listing was refused would silently contribute no files. Every wiki must yield at least
        # one file, so re-list the ones that did not until they all do.
        # One file per wiki, written only when curl succeeded. Four listings writing into one shared
        # output interleave - enwiki's is 20 KB, far past what a single write keeps whole - and that
        # spliced wikimania2015wiki's line into the middle of a wikidatawiki one in the 2026-10 list.
        local dir="$WORK_DIR/list-$snap"
        rm -rf "$dir"; mkdir -p "$dir"
        export MWH_LIST_DIR="$dir"
        for pass in 0 1 2 3 4 5; do
            missing="$(comm -23 "$wikis" <(ls "$dir" | grep '\.tsv$' | sed 's/\.tsv$//' | sort))"
            [ -n "$missing" ] || break
            [ "$pass" = 0 ] || { log "re-listing $(printf '%s\n' "$missing" | wc -l) wikis that did not answer (pass $pass)"; sleep 30; }
            printf '%s\n' "$missing" | xargs -P "$([ "$pass" = 0 ] && echo 4 || echo 2)" -I{} bash -c \
                'set -o pipefail; mwh_list_wiki "$0" "$1" > "$MWH_LIST_DIR/$1.part" && [ -s "$MWH_LIST_DIR/$1.part" ] && mv "$MWH_LIST_DIR/$1.part" "$MWH_LIST_DIR/$1.tsv"' \
                "$snap" {} || true
        done
        [ -z "$missing" ] || die "could not list: $(printf '%s\n' "$missing" | head -5 | tr '\n' ' ')"
        cat "$dir"/*.tsv | sort -u > "$out.tmp"
        # Every line: wiki, range, <snap>.<wiki>.<range>.tsv.bz2, a byte count. Anything else is a
        # parsing failure, and loading around it would leave a hole nobody sees.
        local bad
        bad="$(awk -F'\t' -v s="$snap" 'NF != 4 || $3 != s "." $1 "." $2 ".tsv.bz2" || $4 !~ /^[0-9]+$/' "$out.tmp" | head -3)"
        [ -z "$bad" ] || die "malformed lines in the $snap listing: $bad"
        mv "$out.tmp" "$out"; rm -rf "$dir"
        log "$snap: $(wc -l < "$out") files across $(wc -l < "$wikis") wikis, $(awk -F'\t' '{s += $4} END {printf "%.1f GB", s / 1e9}' "$out") of bzip2"
    fi
    cat "$out"
}

# Keeps only the wikis asked for (MWH_WIKIS, comma separated; all of them by default).
mwh_filter() {
    if [ -z "${MWH_WIKIS:-}" ]; then cat
    else grep -E "^($(echo "$MWH_WIKIS" | tr ',' '|'))$(printf '\t')"; fi
}

# The build is MWH_JOBS files at a time. bzip2 decompression is the cost - about one core and
# 6.5 MB/s of compressed input per file, measured on enwiki 2004-11 - so a serial build of the 550+ GB
# snapshot takes over a day. Three keep the writer, which runs other backfills, from being saturated
# and stay under dumps.wikimedia.org's limit: six concurrent downloads drew 429 for most of them.
: "${MWH_JOBS:=3}"

# mwh_where <wiki> <time_range> -> the predicate that selects exactly one dump file's rows. A file is
# one wiki over one interval of event_timestamp: all-time, a year (YYYY) or a month (YYYY-MM), and the
# intervals of one wiki do not overlap. mwh_load_file checks this against the insert's own row count
# for every file, so the predicate is never trusted for a deletion it has not first been proved on.
mwh_where() {
    local wiki="$1" range="$2"
    case "$range" in
        all-time)
            echo "wiki_db = '$wiki'" ;;
        [0-9][0-9][0-9][0-9])
            echo "wiki_db = '$wiki' AND event_timestamp >= toDateTime('$range-01-01 00:00:00')
                  AND event_timestamp < toDateTime('$range-01-01 00:00:00') + INTERVAL 1 YEAR" ;;
        [0-9][0-9][0-9][0-9]-[0-9][0-9])
            echo "wiki_db = '$wiki' AND event_timestamp >= toDateTime('$range-01 00:00:00')
                  AND event_timestamp < toDateTime('$range-01 00:00:00') + INTERVAL 1 MONTH" ;;
        *) die "unknown time range '$range' for $wiki" ;;
    esac
}

# mwh_qid <snapshot> <wiki> <time_range> -> the query id of that file's insert, a pure function of the file
mwh_qid() { echo "mwh-$1-$(printf '%s' "$2/$3" | md5sum | cut -c1-16)"; }

# mwh_undo <snapshot> <wiki> <time_range> - removes whatever an unfinished load of one file left behind.
# Killing a worker does not stop its INSERT on the server, so that is killed first, by its query id.
mwh_undo() {
    local qid; qid="$(mwh_qid "$1" "$2" "$3")"
    ch_query "KILL QUERY WHERE query_id = '$qid' SYNC" >/dev/null 2>&1 || true
    ch_query "DELETE FROM \`$DB\`.mediawiki_history_staging WHERE $(mwh_where "$2" "$3")
              SETTINGS lightweight_deletes_sync = 2"
}

# mwh_load_file <snapshot> <wiki> <time_range> <file> <bytes>  - one dump file, run by the workers.
# The insert goes straight into the build table. A per-file staging table moved in afterwards was
# tried first and is ruinous on this disk: MOVE PARTITION copies the part object by object on R2, and
# took 335 s for abwiki's 321,106 rows against 9 s for the insert. Instead the file is marked in flight
# in $MWH_RUN_DIR/inflight before the insert and cleared after its ledger row is written; a marker found
# by the next run (mwh_build) means the load was interrupted, and mwh_undo removes its rows by key.
mwh_load_file() {
    local snap="$1" wiki="$2" range="$3" file="$4" bytes="$5"
    local attempt written counted err ok=0 tried=0 fails qid mark where dl
    local run="${MWH_RUN_DIR:?}"
    [ ! -e "$run/blocked" ] || return 0
    export MWH_SNAPSHOT="$snap"
    qid="$(mwh_qid "$snap" "$wiki" "$range")"
    mark="$run/inflight/$qid"
    where="$(mwh_where "$wiki" "$range")"
    # Downloaded first, so that a dropped connection - the likely failure across 675 GB - costs a
    # resumed download rather than an undo, which is a mutation copying every part it touches.
    dl="$run/download/$file"
    mkdir -p "$run/download"
    for attempt in 1 2 3 4 5 6; do
        curl -fsS -C - --max-time 3600 --retry 5 --retry-delay 20 -o "$dl" "$MWH_BASE/$snap/$wiki/$file" 2>/dev/null || true
        [ "$(stat -c %s "$dl" 2>/dev/null || echo 0)" != "$bytes" ] || break
        # A file larger than the listing said is not resumable; start it again.
        [ "$(stat -c %s "$dl" 2>/dev/null || echo 0)" -le "$bytes" ] || rm -f "$dl"
        sleep $((attempt * 30))
    done
    if [ "$(stat -c %s "$dl" 2>/dev/null || echo 0)" = "$bytes" ]; then
        local INSERT_QUERY_ID="$qid" CH_INSERT_ARGS=(--max_insert_threads 4)
        # In flight from here: a crash during the download leaves nothing to undo.
        mkdir -p "$run/inflight"
        printf '%s\t%s\t%s\n' "$snap" "$wiki" "$range" > "$mark"
        for attempt in 1 2 3; do
            [ "$attempt" = 1 ] || mwh_undo "$snap" "$wiki" "$range"
            tried=1
            if err="$(ch_insert_local mediawiki_history_staging \
                      "$(mwh_select "file('$dl', TSVRaw, '$MWH_STRUCT')")" 2>&1)"; then
                ok=1; break
            fi
            warn "$wiki $range: insert attempt $attempt failed: $(tr '\n' ' ' <<<"$err" | cut -c1-300)"
            sleep $((attempt * 30))
        done
    else
        warn "$wiki $range: could not download $file ($(stat -c %s "$dl" 2>/dev/null || echo 0) of $bytes bytes)"
    fi
    rm -f "$dl"
    if [ "$ok" != 1 ]; then
        # Nothing to undo if no insert ever started.
        if [ "$tried" = 0 ] || mwh_undo "$snap" "$wiki" "$range"; then rm -f "$mark"; fi
        # Consecutive failures across all workers; a success truncates the count. A run of refusals
        # is the source blocking us, and the rest of the queue must not be burned on it.
        echo x >> "$run/failures"; fails="$(wc -l < "$run/failures")"
        printf '%s\t%s\n' "$wiki" "$range" >> "$run/failed.tsv"
        if [ "$fails" -ge 8 ]; then
            touch "$run/blocked"
            warn "$fails consecutive files failed; stopping all workers"
        fi
        return 0
    fi
    : > "$run/failures"
    # Two independent counts: what the server says the insert wrote, and what the predicate finds.
    # They differ if a file holds rows outside its interval, and then mwh_undo would be wrong for it.
    written="$(inserted_rows "$qid")"
    counted="$(ch_query "SELECT count() FROM \`$DB\`.mediawiki_history_staging WHERE $where")"
    if [ "$written" != "$counted" ]; then
        printf '%s\t%s\twritten %s, counted %s\n' "$wiki" "$range" "$written" "$counted" >> "$run/failed.tsv"
        touch "$run/blocked"
        warn "$wiki $range: the insert wrote $written rows and its interval holds $counted; stopping (marker kept in $mark)"
        return 0
    fi
    printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$snap" "$wiki" "$range" "$file" "$bytes" "$written" \
        | ch --query "INSERT INTO \`$DB\`.mediawiki_history_files_staging (snapshot, wiki_db, time_range, file, bytes, rows) FORMAT TSV"
    rm -f "$mark"
}

# mwh_build <snapshot>
# Loads every file of the snapshot that mediawiki_history_files_staging does not record yet, so an
# interrupted build resumes from its own table state, and refuses to finish unless every listed file
# is recorded and the recorded row counts add up to the build table's.
mwh_build() {
    local snap="$1" t have files rows
    local list="$WORK_DIR/todo-$snap.tsv" want="$WORK_DIR/want-$snap.tsv" done_="$WORK_DIR/done-$snap.tsv"
    export MWH_RUN_DIR="$WORK_DIR"
    rm -f "$WORK_DIR/blocked" "$WORK_DIR/failures" "$WORK_DIR/failed.tsv"
    # Files whose load was interrupted: their rows come out by key before they are queued again. A
    # marker whose file reached the ledger is the instant between the ledger insert and the rm.
    # All of them in one DELETE: each is a mutation copying every part it touches, and on the shared
    # writer one took eight to nine minutes for a 14-million-row table.
    local m s w r pred="" names=""
    for m in "$WORK_DIR"/inflight/*; do
        [ -f "$m" ] || continue
        IFS=$'\t' read -r s w r < "$m"
        if [ "$(ch_query "SELECT count() FROM \`$DB\`.mediawiki_history_files_staging WHERE snapshot = '$s' AND wiki_db = '$w' AND time_range = '$r'")" = 0 ]; then
            ch_query "KILL QUERY WHERE query_id = '$(mwh_qid "$s" "$w" "$r")' SYNC" >/dev/null 2>&1 || true
            pred="${pred:+$pred OR }($(mwh_where "$w" "$r"))"
            names="$names $w/$r"
        fi
    done
    if [ -n "$pred" ]; then
        log "removing the rows of interrupted loads:$names"
        ch_query "DELETE FROM \`$DB\`.mediawiki_history_staging WHERE $pred SETTINGS lightweight_deletes_sync = 2"
    fi
    rm -rf "$WORK_DIR/inflight"
    mwh_file_list "$snap" | mwh_filter > "$want"
    [ -s "$want" ] || die "no files to load for snapshot $snap${MWH_WIKIS:+ and wikis $MWH_WIKIS}"
    ch_query "SELECT wiki_db, time_range FROM \`$DB\`.mediawiki_history_files_staging WHERE snapshot = '$snap' FORMAT TSV" > "$done_"
    # Largest first, so the long files do not all end up at the tail with one worker left.
    # FILENAME, not NR == FNR: on a fresh build the ledger is empty, and NR == FNR is then true of
    # every line of the second file, which made the whole snapshot look loaded.
    awk -F'\t' -v done_="$done_" 'FILENAME == done_ { have[$1 "\t" $2] = 1; next } !(($1 "\t" $2) in have)' "$done_" "$want" \
        | sort -t$'\t' -k4,4nr > "$list"
    log "$(wc -l < "$want") files in the snapshot, $(wc -l < "$list") still to load ($(awk -F'\t' '{s += $4} END {printf "%.1f GB", s / 1e9}' "$list") of bzip2), $MWH_JOBS at a time"
    if [ -s "$list" ]; then
        # The workers are populate/run.sh --unit, whatever action started the build.
        DATASETS_NO_LOCK=1 xargs -a "$list" -d '\n' -P "$MWH_JOBS" -I{} \
            bash -c 'IFS=$'"'"'\t'"'"' read -r w r f b <<<"$1"; exec "$0" --unit "$2" "$w" "$r" "$f" "$b"' \
            "$DATASET_DIR/populate/run.sh" {} "$snap" || true
    fi
    [ ! -e "$WORK_DIR/blocked" ] || die "dumps.wikimedia.org refused file after file; stopped. Rerun to resume."
    [ ! -s "$WORK_DIR/failed.tsv" ] || die "$(wc -l < "$WORK_DIR/failed.tsv") files failed (see $WORK_DIR/failed.tsv); rerun to resume"
    have="$(ch_query "SELECT count() FROM \`$DB\`.mediawiki_history_files_staging WHERE snapshot = '$snap'")"
    [ "$have" -ge "$(wc -l < "$want")" ] || die "only $have of $(wc -l < "$want") files are recorded"
    files="$(ch_query "SELECT sum(rows) FROM \`$DB\`.mediawiki_history_files_staging")"
    rows="$(ch_query "SELECT count() FROM \`$DB\`.mediawiki_history_staging")"
    [ "$files" = "$rows" ] || die "the build table has $rows rows and the files table accounts for $files; MWH_RESTART=1 to rebuild"
    log "$have files, $rows rows in the build table"
}

# mwh_load <snapshot>: builds both staging tables and swaps them in together.
mwh_load() {
    local snap="$1"
    export MWH_SNAPSHOT="$snap"
    if [ "${MWH_RESTART:-0}" = 1 ]; then
        ch_query "DROP TABLE IF EXISTS \`$DB\`.mediawiki_history_staging $DROP_LIMITS"
        ch_query "DROP TABLE IF EXISTS \`$DB\`.mediawiki_history_files_staging $DROP_LIMITS"
        rm -rf "$WORK_DIR/inflight"   # their rows went with the table
    fi
    # Not create_staging: it drops what is there, and here the staging tables are the resume state.
    ch_query "CREATE TABLE IF NOT EXISTS \`$DB\`.mediawiki_history_staging AS \`$DB\`.mediawiki_history"
    ch_query "CREATE TABLE IF NOT EXISTS \`$DB\`.mediawiki_history_files_staging AS \`$DB\`.mediawiki_history_files"
    # A half-built older snapshot cannot be resumed into this one.
    if [ "$(ch_query "SELECT countIf(snapshot != '$snap') FROM \`$DB\`.mediawiki_history_files_staging")" != 0 ]; then
        die "the staging tables hold a build of another snapshot; MWH_RESTART=1 to discard it, or MWH_SNAPSHOT to finish it"
    fi
    mwh_build "$snap"
    [ "$(ch_query "SELECT count() FROM \`$DB\`.mediawiki_history_staging")" != 0 ] || die "nothing was loaded"
    log "swapping the $snap snapshot in"
    replace_from_staging mediawiki_history mediawiki_history_staging
    replace_from_staging mediawiki_history_files mediawiki_history_files_staging
}
