# Retrosheet: the play-by-play record of major-league baseball, back to 1871.
#
# https://www.retrosheet.org/ - free to redistribute, with a required notice; see the README.
#
# One download does it all. alldata.zip is 345 MB and holds 8,521 files: the 161-field game
# logs, the event files that transcribe every pitch and play, the biographical file, and the
# park and team registers. 2.2 GB unpacked, six tables, 18.5 million rows, about ten minutes.
#
# The archive is a snapshot, not an increment. Retrosheet restates everything on each release -
# a corrected 1912 box score arrives in the same zip as last October - so the tables are
# replaced whole on every run and there is no ledger to keep.
#
# The archive repeats itself and the converter chooses one source per table; which, and why, is
# in the docstring of convert.py. Nothing here decodes the event grammar: that is cwevent's job,
# and the README says what `event_type` does and does not count.

RETROSHEET_URL="${RETROSHEET_URL:-https://www.retrosheet.org/downloads/alldata.zip}"

# The TSV the converter writes for each table, in load order: the small reference tables first,
# so that a failure in the 18-million-row one does not leave the collection with no people in it.
retrosheet_tables() {
    cat <<'LIST'
people.tsv      retrosheet_people
teams.tsv       retrosheet_teams
parks.tsv       retrosheet_parks
ejections.tsv   retrosheet_ejections
games.tsv       retrosheet_games
plays.tsv       retrosheet_plays
LIST
}

# retrosheet_load <directory of TSVs>
retrosheet_load() {
    local dir="$1" tsv table stage n
    while read -r tsv table; do
        [ -n "$table" ] || continue
        [ -s "$dir/$tsv" ] || die "$tsv is empty or missing; the conversion did not finish"
        stage="$(create_staging "$table")"
        # Straight into the staging table over the native protocol. The TSVs are on this host,
        # not in the server's user_files directory, so file() on the server cannot see them.
        ch --max_insert_block_size=65536 \
           --query "INSERT INTO \`$DB\`.\`$stage\` FORMAT TSV" < "$dir/$tsv" || {
            ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$stage\`"; die "$table: the load failed"; }
        replace_from_staging "$table" "$stage"
        n="$(table_rows "$table")"
        [ "${n:-0}" -gt 0 ] || die "$table: loaded nothing"
        log "$table: $(printf "%'d" "$n") rows"
    done < <(retrosheet_tables)
}

# retrosheet_run - download, convert, load. Shared by populate and update, which differ only in
# whether they insist on re-fetching the zip.
retrosheet_run() {
    local zip="$WORK_DIR/alldata.zip" out="$WORK_DIR/tsv"
    fetch "$RETROSHEET_URL" "$zip"
    [ -s "$zip" ] || die "the archive did not download"
    unzip -tq "$zip" >/dev/null 2>&1 || die "the archive is not a readable zip"
    rm -rf "$out"; mkdir -p "$out"
    log "converting $(du -h "$zip" | cut -f1) of archive"
    python3 "$DATASET_DIR/convert.py" "$zip" "$out" || die "the conversion failed"
    retrosheet_load "$out"
    rm -rf "$out"
}
