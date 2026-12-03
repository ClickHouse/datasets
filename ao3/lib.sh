# AO3: the Archive of Our Own's one-time data release of 2021, works and tags.
#
# https://archiveofourown.org/admin_posts/18804 ("Selective data dump for fan statisticians",
# 2021-03-21) links one zip of two CSVs, 417 MB, made on 2021-02-26. AO3 said it hoped to release
# data regularly one day and has not, so this is frozen: there is no update, only the populate.
#
# No license is stated. AO3 offered it as "a one-time release of data for all of our users" and
# asked to hear about projects that use it; the README says so.

AO3_ZIP_URL="${AO3_ZIP_URL:-https://media.archiveofourown.org/ao3/stats/2021/02/26/20210226-stats.zip}"
AO3_ZIP_BYTES=437117255
AO3_WORKS_ROWS=7269693
AO3_TAGS_ROWS=14467138

# ao3_load <table> <select> <rows>
ao3_load() {
    local t="$1" sel="$2" want="$3" staged n
    staged="$(create_staging "$t")"
    ch_insert_local "$staged" "$sel" || {
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$staged\`"; die "$t: the load failed"; }
    n="$(table_rows "$staged")"
    if [ "$n" != "$want" ]; then
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$staged\`"
        die "$t: loaded $n rows, the release has $want"
    fi
    replace_from_staging "$t" "$staged"
    log "$t: $(printf "%'d" "$n") rows"
}

ao3_run() {
    local zip="$WORK_DIR/20210226-stats.zip" dir="$WORK_DIR/csv"
    fetch "$AO3_ZIP_URL" "$zip" || die "could not download the release"
    [ "$(stat -c %s "$zip")" = "$AO3_ZIP_BYTES" ] \
        || die "the zip is $(stat -c %s "$zip") bytes, not the $AO3_ZIP_BYTES released"
    rm -rf "$dir"; mkdir -p "$dir"
    unzip -q -o "$zip" -d "$dir" || die "could not unpack the release"

    # The works file has no id. Number the rows by their position, which is safe because no field
    # in it can hold a newline: the only quotes in the file are three empty tag lists.
    awk 'NR > 1 { print NR - 1 "," $0 }' "$dir/works-20210226.csv" > "$dir/works-numbered.csv"
    rm -f "$dir/works-20210226.csv"

    # Read positionally (CSV, not CSVWithNames): the header has a trailing comma that names a
    # seventh column the rows do not have, and by-name matching fills absent columns with
    # defaults in silence. Booleans and numbers are checked rather than coerced, so a value that
    # is neither 'true' nor 'false' fails the load instead of becoming false. The source columns
    # are named apart from the output ones, because an alias shadows the column it is named after.
    ao3_load ao3_works "
        SELECT toUInt32(n) AS work_number,
               toDate(d) AS creation_date,
               lang AS language,
               r = 'true' AS restricted,
               c = 'true' AS complete,
               toUInt32OrNull(nullIf(wc, '')) AS word_count,
               arrayMap(x -> toUInt32(x), arrayFilter(x -> x != '', splitByChar('+', t))) AS tags
        FROM file('$dir/works-numbered.csv', CSV,
                  'n String, d String, lang String, r String, c String, wc String, t String')
        WHERE throwIf(r NOT IN ('true', 'false') OR c NOT IN ('true', 'false')
                      OR (wc != '' AND toUInt32OrNull(wc) IS NULL),
                      'a works row has a flag that is not true/false or a word count that is not a number') = 0" "$AO3_WORKS_ROWS"

    ao3_load ao3_tags "
        SELECT toUInt32(c_id) AS id,
               c_type AS type,
               c_name AS name,
               c_canonical = 'true' AS canonical,
               toUInt32(c_count) AS cached_count,
               toUInt32OrNull(nullIf(c_merger, '')) AS merger_id
        FROM file('$dir/tags-20210226.csv', CSV,
                  'c_id String, c_type String, c_name String, c_canonical String, c_count String, c_merger String')
        WHERE throwIf(c_canonical NOT IN ('true', 'false'), 'canonical is not true/false') = 0
        SETTINGS input_format_csv_skip_first_lines = 1" "$AO3_TAGS_ROWS"

    rm -rf "$dir"
    log "done; the zip is kept in $WORK_DIR, since the release will not change"
}
