# nflverse: play-by-play for every NFL game since 1999, one Parquet file per season.
#
# https://github.com/nflverse/nflverse-data - CC BY 4.0
#
# The release assets are stable URLs: play_by_play_<year>.parquet under the `pbp` release tag,
# 13-20 MB each, 467 MB for 1999-2024. A season is the unit of work and the ledger is the table
# itself - a season already loaded is skipped - because nflverse rewrites the current season's
# file after every week and leaves the finished ones alone.
#
# Forty of the file's 372 columns are loaded; see nflverse_plays.sql for which and why.
#
# The SELECT lives in populate/ rather than beside the table definition, because create_tables
# runs every *.sql in the dataset's own directory and would try to execute it as one.

NFLVERSE_BASE="${NFLVERSE_BASE:-https://github.com/nflverse/nflverse-data/releases/download/pbp}"
NFLVERSE_FIRST="${NFLVERSE_FIRST:-1999}"

# nflverse_select <parquet> <season> - the SELECT that reads one season's file.
nflverse_select() {
    sed -e "s|{season}|$2|" -e "s|{file}|$1|" "$DATASET_DIR/populate/select.sql"
}

# nflverse_season <year> - download it, replace that season's rows, or skip it if it is done.
# Returns 1 if the season is not published yet, which is how the caller knows to stop.
nflverse_season() {
    local y="$1" f="$WORK_DIR/pbp_$y.parquet" n stage
    local url="$NFLVERSE_BASE/play_by_play_$y.parquet"
    url_exists "$url" || return 1
    fetch "$url" "$f" || return 1
    stage="$(create_staging nflverse_plays "nflverse_plays_staging_$y")"
    if ! ch_insert_local "$stage" "$(nflverse_select "$f" "$y")"; then
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$stage\`"; rm -f "$f"; die "$y: the load failed"
    fi
    n="$(ch_query "SELECT count() FROM \`$DB\`.\`$stage\`")"
    [ "${n:-0}" -gt 0 ] || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$stage\`"; rm -f "$f"; die "$y: loaded nothing"; }
    # The season is replaced rather than appended: nflverse rewrites the current season's file
    # every week, so a re-run of a season in progress must not double it.
    ch_query "DELETE FROM \`$DB\`.nflverse_plays WHERE season = $y" 2>/dev/null \
        || ch_query "ALTER TABLE \`$DB\`.nflverse_plays DELETE WHERE season = $y SETTINGS mutations_sync = 2"
    append_from_staging nflverse_plays "$stage"
    rm -f "$f"
    log "$y: $(printf "%'d" "$n") plays"
}
