# Backblaze Drive Stats: https://www.backblaze.com/cloud-storage/resources/hard-drive-test-data
#
# 45 zip archives - annual for 2013-2015, quarterly since 2016 - each holding one CSV per day with a
# row per drive. About 35 GB packed. Backblaze asks only that they are cited as the source and that
# the data is not sold; publishing it free with attribution is squarely inside that.
#
# The schema is the whole problem. It has grown almost every quarter for thirteen years: the SMART
# attribute set changes, `vault_id` appears in 2021, `datacenter` and `cluster_id` in 2023. Reading
# by column position would silently shift every value after an inserted column, so every daily file
# is read with CSVWithNames and matched by header name against the union of all 197 columns that
# have ever appeared. A file that lacks a column leaves it null; a file that gains one Backblaze has
# not published before is a loud error rather than a silent truncation.
#
# A quarter is the unit of work, recorded in backblaze_files once its days are in - so a load can be
# stopped between quarters and picked up later. Re-running one costs nothing but time: the sort key
# (model, serial_number, date) is exactly a drive-day, so ReplacingMergeTree collapses a repeated
# insert rather than doubling it.

BACKBLAZE_BASE="https://f001.backblazeb2.com/file/Backblaze-Hard-Drive-Data"
BACKBLAZE_UA="ClickHouse-datasets/1.0 (+https://github.com/ClickHouse/datasets; milovidov@clickhouse.com)"
BACKBLAZE_PAGE="https://www.backblaze.com/cloud-storage/resources/hard-drive-test-data"

# backblaze_archives -> "<name>\t<bytes>" for every published archive, oldest first.
# Taken from the page rather than guessed from a date range: Backblaze names them inconsistently
# (data_2013.zip but data_Q1_2016.zip) and the current quarter appears when it appears.
backblaze_archives() {
    local f="$WORK_DIR/archives.tsv" page="$WORK_DIR/page.html" name sz
    if [ ! -s "$f" ]; then
        curl -sSL --max-time 300 -A "$BACKBLAZE_UA" "$BACKBLAZE_PAGE" -o "$page" \
            || die "could not fetch the Drive Stats page"
        grep -oE "$BACKBLAZE_BASE/data[^\"]*\.zip" "$page" | sort -u | while read -r u; do
            name="$(basename "$u")"
            sz="$(curl -sSIL --max-time 60 -A "$BACKBLAZE_UA" "$u" | grep -i '^content-length' | tail -1 | tr -dc '0-9')"
            printf '%s\t%s\n' "$name" "${sz:-0}"
        done | sort -t_ -k2,2 > "$f.tmp"
        [ -s "$f.tmp" ] || die "no archives found on the page - it has probably been restructured"
        mv "$f.tmp" "$f"
    fi
    # Annual archives first (data_2013..2015), then the quarterly ones in date order.
    { grep -E '^data_[0-9]{4}\.zip' "$f" | sort; grep -E '^data_Q[1-4]_' "$f" \
        | sed -E 's/^data_Q([1-4])_([0-9]{4})\.zip/\2 \1 &/' | sort -k1,1 -k2,2n | cut -d' ' -f3-; }
}

# backblaze_period <name> -> '2013' or '2026 Q1'
backblaze_period() {
    case "$1" in
        data_Q*) sed -E 's/^data_Q([1-4])_([0-9]{4})\.zip$/\2 Q\1/' <<<"$1" ;;
        *)       sed -E 's/^data_([0-9]{4})\.zip$/\1/' <<<"$1" ;;
    esac
}

# backblaze_load_archive <table> <ledger> <name> <bytes>
backblaze_load_archive() {
    cd "$WORK_DIR"
    local t="$1" ledger="$2" name="$3" bytes="$4"
    local dir="${name%.zip}" before after days
    curl -sSL --max-time 3600 -A "$BACKBLAZE_UA" "$BACKBLAZE_BASE/$name" -o "$name" \
        || { warn "$name: download failed"; rm -f "$name"; return 1; }
    rm -rf "$dir"; mkdir -p "$dir"
    # -x __MACOSX: the 2013 archive was zipped on a Mac and carries a resource fork beside every
    # CSV (__MACOSX/2013/._2013-09-04.csv). They match *.csv and are not CSV at all.
    unzip -qo "$name" -d "$dir" -x '__MACOSX/*' \
        || { warn "$name: not a readable zip"; rm -rf "$dir" "$name"; return 1; }
    find "$dir" -name '._*' -delete
    rm -f "$name"
    # Days that have been through a spreadsheet are dropped, by what they look like.
    #
    # Backblaze occasionally publishes a daily file that has been opened and re-saved in
    # Excel. 2018-02-25.csv and 2019-06-17.csv are both like this and there may be more: every
    # line ending becomes a bare CR, the dates read `2/25/18` instead of `2018-02-25`, and
    # `capacity_bytes` reads `4.00079E+12` where the drive is 4000787030016 bytes. The CR
    # alone is survivable - input_format_csv_allow_cr_end_of_line below, which is off by
    # default and is why ClickHouse read a whole 400 MB file as one header line and complained
    # about a column called `smart_255_raw2/25/18`. The rounding to six significant digits is
    # not: loading it would put capacities and SMART counts into the table that are wrong in
    # their last digits and indistinguishable from real ones.
    #
    # The test is the date column of the first data row, which is the one field whose correct
    # form is unmistakable, and it catches the CR by normalising it first. Naming the files
    # instead was the first attempt and lasted one quarter. Without this the whole quarter
    # failed and was never recorded, so it looked pending for ever and reloaded its first
    # 523,272 rows on every attempt.
    local dropped=0 f first
    while IFS= read -r f; do
        # 64 KB, because the header alone is 2-3 KB: 197 column names in the current schema,
        # 3,308 bytes of them. Reading 400 never reached the second line, so `first` came back
        # empty for every file and the first run of this dropped all 91 days of Q2 2019.
        first="$(head -c 65536 "$f" | tr '\r' '\n' | grep -v '^$' | sed -n 2p | cut -d, -f1)"
        case "$first" in
            [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]) ;;
            *) log "$name: dropping $(basename "$f") - its first date reads '$first', which is a spreadsheet's work"
               rm -f "$f"; dropped=$((dropped + 1)) ;;
        esac
    done < <(find "$dir" -name '*.csv')
    [ "$dropped" = 0 ] || warn "$name: $dropped day(s) dropped as unrecoverable"
    days="$(find "$dir" -name '*.csv' | wc -l)"
    [ "$days" -gt 0 ] || { warn "$name: no daily CSVs inside"; rm -rf "$dir"; return 1; }
    before="$(ch_query "SELECT count() FROM \`$DB\`.\`$t\`")"
    # One insert for the whole quarter. The glob keeps it to a single pass and lets the reader match
    # each file's own header, which is what makes a changing schema safe.
    ch_insert_local "$t" "
        SELECT * FROM file('$dir/**/*.csv', CSVWithNames, '$(backblaze_structure "$t")')" \
        --input_format_with_names_use_header 1 --input_format_skip_unknown_fields 0 \
        --input_format_csv_empty_as_default 1 --input_format_csv_allow_cr_end_of_line 1 \
        || { warn "$name: insert failed"; rm -rf "$dir"; return 1; }
    after="$(ch_query "SELECT count() FROM \`$DB\`.\`$t\`")"
    ch_query "INSERT INTO \`$DB\`.\`$ledger\` VALUES
        ('$name', '$(backblaze_period "$name")', $days, $bytes, $((after - before)), now())" >/dev/null
    rm -rf "$dir"
    log "$name: $days days, $((after - before)) drive-days"
}

# backblaze_structure <table> -> the table's own columns, cached per run
backblaze_structure() {
    local f="$WORK_DIR/structure.txt"
    [ -s "$f" ] || ch_query "SELECT arrayStringConcat(groupArray(concat('\`', name, '\` ', type)), ', ')
        FROM (SELECT name, type FROM system.columns
              WHERE database = '$DB' AND table = '$1' ORDER BY position)" > "$f"
    cat "$f"
}

# backblaze_load <table> <ledger>
backblaze_load() {
    cd "$WORK_DIR"
    local t="$1" ledger="$2" name bytes done_file total n=0 limit="${BACKBLAZE_ARCHIVES:-0}"
    done_file="$WORK_DIR/done.txt"
    ch_query "SELECT name FROM \`$DB\`.\`$ledger\` FINAL ORDER BY name" > "$done_file"
    total="$(backblaze_archives | wc -l)"
    log "$(wc -l < "$done_file") of $total archives already loaded"
    while IFS=$'\t' read -r name bytes; do
        grep -qxF "$name" "$done_file" 2>/dev/null && continue
        [ "$limit" = 0 ] || [ "$n" -lt "$limit" ] || { log "stopping at BACKBLAZE_ARCHIVES=$limit"; break; }
        backblaze_load_archive "$t" "$ledger" "$name" "$bytes" || true
        n=$((n + 1))
    done < <(backblaze_archives)
    log "this run loaded $n archive(s); $(ch_query "SELECT count() FROM \`$DB\`.\`$ledger\` FINAL") of $total in total"
}
