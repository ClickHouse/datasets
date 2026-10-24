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
        xargs -a "$wikis" -P 4 -I{} bash -c 'mwh_list_wiki "$0" "$1"' "$snap" {} > "$out.tmp"
        for pass in 1 2 3 4 5; do
            missing="$(comm -23 "$wikis" <(cut -f1 "$out.tmp" | sort -u))"
            [ -n "$missing" ] || break
            log "re-listing $(printf '%s\n' "$missing" | wc -l) wikis that did not answer (pass $pass)"
            printf '%s\n' "$missing" | xargs -P 2 -I{} bash -c 'mwh_list_wiki "$0" "$1"' "$snap" {} >> "$out.tmp"
        done
        [ -z "$missing" ] || die "could not list: $(printf '%s\n' "$missing" | head -5 | tr '\n' ' ')"
        sort -u "$out.tmp" > "$out" && rm -f "$out.tmp"
        log "$snap: $(wc -l < "$out") files across $(wc -l < "$wikis") wikis"
    fi
    cat "$out"
}

# Keeps only the wikis asked for (MWH_WIKIS, comma separated; all of them by default).
mwh_filter() {
    if [ -z "${MWH_WIKIS:-}" ]; then cat
    else grep -E "^($(echo "$MWH_WIKIS" | tr ',' '|'))$(printf '\t')"; fi
}

# mwh_build <snapshot> <data staging> <files staging>
# Loads every file of the snapshot that the files staging table does not record yet, so an interrupted
# build resumes from its own table state. The data goes in first and the marker second, which means a
# run killed mid-file re-inserts that one file; MWH_RESTART=1 drops both staging tables and starts over.
mwh_build() {
    local snap="$1" s="$2" sf="$3" wiki range file bytes total prev loaded=0 skipped=0
    local -A have=()
    while IFS=$'\t' read -r wiki range; do
        [ -z "$wiki" ] || have["$wiki/$range"]=1
    done < <(ch_query "SELECT wiki_db, time_range FROM \`$DB\`.\`$sf\` WHERE snapshot = '$snap' FORMAT TSV")
    [ ${#have[@]} -eq 0 ] || log "resuming: ${#have[@]} files already loaded into the staging table"
    prev="$(ch_query "SELECT count() FROM \`$DB\`.\`$s\`")"

    while IFS=$'\t' read -r wiki range file bytes; do
        [ -n "$file" ] || continue
        if [ -n "${have["$wiki/$range"]:-}" ]; then skipped=$((skipped + 1)); continue; fi
        ch_query "INSERT INTO \`$DB\`.\`$s\` $(mwh_select "url('$MWH_BASE/$snap/$wiki/$file', TSVRaw, '$MWH_STRUCT')") \
                  SETTINGS max_insert_threads = 8, max_download_threads = 4"
        total="$(ch_query "SELECT count() FROM \`$DB\`.\`$s\`")"
        printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$snap" "$wiki" "$range" "$file" "$bytes" "$((total - prev))" \
            | ch --query "INSERT INTO \`$DB\`.\`$sf\` (snapshot, wiki_db, time_range, file, bytes, rows) FORMAT TSV"
        prev="$total"
        loaded=$((loaded + 1))
        [ $((loaded % 50)) -ne 0 ] || log "$loaded files loaded ($(numfmt --to=si "$total" 2>/dev/null || echo "$total") rows)"
    done < <(mwh_file_list "$snap" | mwh_filter)
    log "$loaded files loaded, $skipped already present, $(ch_query "SELECT count() FROM \`$DB\`.\`$s\`") rows in the staging table"
}

# mwh_load <snapshot>: builds both staging tables and swaps them in together.
mwh_load() {
    local snap="$1" s sf
    export MWH_SNAPSHOT="$snap"
    if [ "${MWH_RESTART:-0}" = 1 ]; then
        ch_query "DROP TABLE IF EXISTS \`$DB\`.mediawiki_history_staging"
        ch_query "DROP TABLE IF EXISTS \`$DB\`.mediawiki_history_files_staging"
    fi
    # Not create_staging: it drops what is there, and here the staging tables are the resume state.
    ch_query "CREATE TABLE IF NOT EXISTS \`$DB\`.mediawiki_history_staging AS \`$DB\`.mediawiki_history"
    ch_query "CREATE TABLE IF NOT EXISTS \`$DB\`.mediawiki_history_files_staging AS \`$DB\`.mediawiki_history_files"
    s=mediawiki_history_staging; sf=mediawiki_history_files_staging
    mwh_build "$snap" "$s" "$sf"
    [ "$(ch_query "SELECT count() FROM \`$DB\`.\`$s\`")" != 0 ] || die "nothing was loaded"
    log "swapping the $snap snapshot in"
    replace_from_staging mediawiki_history "$s"
    replace_from_staging mediawiki_history_files "$sf"
}
