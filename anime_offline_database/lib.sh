# anime-offline-database: one entry per anime, merged across ten anime sites.
#
# https://github.com/manami-project/anime-offline-database - ODbL 1.0 + DbCL 1.0
#
# Published as GitHub release assets, named by year and week (2026-27); `releases/latest`
# redirects to the newest. 6 MB of zstd, 62 MB of JSON lines, 41,537 entries on 2026-07-04.
# Releases used to be weekly and have been irregular in 2026 - the newest at the time of writing
# is from July - so the update checks weekly and does nothing when there is nothing new.
#
# A snapshot: entries are merged, split and dropped between releases, so the table is replaced
# whole, and the release it came from is in every row.

AOD_URL="${AOD_URL:-https://github.com/manami-project/anime-offline-database/releases/latest/download/anime-offline-database.jsonl.zst}"

aod_run() {
    local zst="$WORK_DIR/anime-offline-database.jsonl.zst" rows="$WORK_DIR/rows.jsonl"
    local release have n staged
    FETCH_FORCE=1 fetch "$AOD_URL" "$zst" || die "could not download the release"
    zstd -dcq "$zst" | python3 "$DATASET_DIR/convert.py" > "$rows" 2> "$WORK_DIR/convert.log" \
        || die "convert.py failed: $(tail -n3 "$WORK_DIR/convert.log")"
    n="$(wc -l < "$rows")"
    release="$(head -n1 "$rows" | python3 -c 'import json, sys; print(json.loads(sys.stdin.read())["release"])')"
    have="$(ch_query "SELECT any(release) FROM \`$DB\`.anime_offline_database")"
    if [ "${AOD_FORCE:-0}" != 1 ] && [ "$have" = "$release" ] \
       && [ "$(table_rows anime_offline_database)" = "$n" ]; then
        log "release $release is already loaded ($n entries); nothing to do"
        rm -f "$rows"; return 0
    fi
    log "loading release $release: $n entries"
    staged="$(create_staging anime_offline_database)"
    if ! ch --input_format_skip_unknown_fields=0 \
            --query "INSERT INTO \`$DB\`.\`$staged\` FORMAT JSONEachRow" < "$rows"; then
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$staged\`"
        die "the insert failed"
    fi
    [ "$(table_rows "$staged")" = "$n" ] || {
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$staged\`"; die "the staging table does not hold $n rows"; }
    replace_from_staging anime_offline_database "$staged"
    rm -f "$rows"
    log "done: release $release, $(table_rows anime_offline_database) entries"
}
