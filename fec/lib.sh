# FEC: every itemised dollar in American federal politics since 1978.
#
# https://www.fec.gov/data/browse-data/?tab=bulk-data - works of the US government, public
# domain. The FEC asks that the data not be used to solicit contributions, which is a
# restriction on use rather than on redistribution; see the README.
#
# The bulk files live in a GovCloud bucket that www.fec.gov 302s to. It is public and
# listable, but it is in the aws-us-gov partition, so the ordinary CLI cannot see it and this
# uses plain HTTPS.
#
# A file is pipe-delimited with no header and no quoting, which is simple until a value
# contains a backslash - 14 rows of the 1980 contributions file end an employer name with one
# - and in TSV a trailing backslash escapes the tab after it and merges two columns. So the
# conversion escapes backslashes and tabs before turning pipes into tabs. ClickHouse's own
# CustomSeparated with Raw escaping was tried first and reads the whole line into the first
# field; with CSV escaping the 122 rows that contain a double quote would be misparsed.
#
# Column names come from the FEC's published header files rather than from this script, so a
# column that upstream adds or renames fails the load loudly instead of shifting the rest.
#
# Every run rebuilds a table whole. The FEC restates a cycle for months as amended filings
# arrive, and with no partitions there is no cheap way to replace one cycle in place; at 23 GB
# for the entire archive it is simpler and safer to load all the cycles into a staging table
# and swap it in, which is what f1db and retrosheet do for the same reason. The unit of work
# is therefore a kind, not a cycle.

FEC_BUCKET="${FEC_BUCKET:-https://cg-519a459a-0ea3-42c2-b7bc-fa1143481f74.s3-us-gov-west-1.amazonaws.com/bulk-downloads}"
FEC_HEADERS="${FEC_HEADERS:-https://www.fec.gov/files/bulk-downloads/data_dictionaries}"
FEC_FIRST_CYCLE="${FEC_FIRST_CYCLE:-1980}"
FEC_UA="${FEC_UA:-ClickHouse public datasets (datasets@clickhouse.com)}"

# kind  table  zip-name-prefix
fec_kinds() {
    cat <<'LIST'
cn      fec_candidates                  cn
cm      fec_committees                  cm
ccl     fec_candidate_committee_links   ccl
indiv   fec_individual_contributions    indiv
pas2    fec_committee_contributions     pas2
oth     fec_committee_transfers         oth
oppexp  fec_operating_expenditures      oppexp
LIST
}

# fec_cycles -> the even years the FEC has published, oldest first. 2028 and later are empty
# placeholder folders, so the list stops at the current cycle.
fec_cycles() {
    local last
    last="$(sql_scalar "toUInt16(toYear(today()) + (toYear(today()) % 2))")"
    local y="$FEC_FIRST_CYCLE"
    while [ "$y" -le "$last" ]; do echo "$y"; y=$((y + 2)); done
}

# fec_structure <kind> -> "c1 String, c2 String, ..." with as many columns as the FEC's
# header file declares. Fails if the header cannot be read: guessing the width would shift
# every column silently.
fec_structure() {
    local kind="$1" hdr n
    hdr="$(curl -fsSL --max-time 60 -A "$FEC_UA" "$FEC_HEADERS/${kind}_header_file.csv" | head -1 | tr -d '\r')"
    case "$hdr" in ''|'<'*) die "$kind: could not read the header file" ;; esac
    n="$(awk -F, '{print NF}' <<<"$hdr")"
    python3 -c "print(', '.join('c%d String' % (i+1) for i in range($n)))"
}

# fec_fetch <prefix> <cycle> -> path to the unpacked data file, or empty if not published.
fec_fetch() {
    local prefix="$1" cycle="$2" yy zip dir txt
    yy="${cycle: -2}"
    zip="$WORK_DIR/$prefix$yy.zip"; dir="$WORK_DIR/$prefix$yy"
    curl -fsS --max-time 1800 --retry 5 --retry-delay 10 --retry-all-errors \
         -A "$FEC_UA" -o "$zip" "$FEC_BUCKET/$cycle/$prefix$yy.zip" 2>/dev/null || { rm -f "$zip"; return 1; }
    rm -rf "$dir"; mkdir -p "$dir"
    unzip -q -o "$zip" -d "$dir" 2>/dev/null || { rm -rf "$zip" "$dir"; return 1; }
    rm -f "$zip"
    # -maxdepth 1, and that is the whole point. From 2012 the contribution zips contain the
    # complete file *and* a by_date/ directory holding the same rows split into a dozen date
    # ranges - 14 files for indiv18, of which itcont.txt is all 21,730,731 rows and each
    # by_date slice is about two million. A plain find returns one of the slices first, so
    # every recent cycle loaded a twelfth of itself and the row count still reconciled,
    # because it reconciled against the slice.
    txt="$(find "$dir" -maxdepth 1 -type f \( -name '*.txt' -o -name '*.csv' \) | head -1)"
    [ -n "$txt" ] || { rm -rf "$dir"; return 1; }
    echo "$txt"
}

# fec_kind <kind> <table> <prefix> - every cycle of one kind, into a staging table, swapped
# in at the end. A cycle that is not published is skipped quietly; the FEC did not file every
# kind in every year.
#
# Each cycle's row count is checked against the line count of the file it came from. That is
# not belt and braces: on the first full run every cycle from 2012 on loaded a fraction of
# its rows - 470 of 3,372,139 for 2012 - with no error anywhere, the server logging
# QueryFinish for exactly the short count. Re-running the identical pipeline by hand loaded
# all of it, so whatever truncated the stream was transient and happened under load. An
# insert that exits zero having written a fiftieth of the rows is the failure this collection
# is built to catch, and nothing here was catching it.
fec_kind() {
    local kind="$1" table="$2" prefix="$3"
    local struct stage cycle txt dir lines before after got total cycles_loaded=0
    struct="$(fec_structure "$kind")"
    stage="$(create_staging "$table")"
    while read -r cycle; do
        txt="$(fec_fetch "$prefix" "$cycle")" || continue
        dir="$(dirname "$txt")"
        lines="$(wc -l < "$txt")"
        before="$(ch_query "SELECT count() FROM \`$DB\`.\`$stage\`")"
        if ! sed -e 's/\\/\\\\/g' -e 's/\t/\\t/g' "$txt" | tr -d '\r' | tr '|' '\t' \
             | clickhouse local --input-format TSV --structure "$struct" \
                 --input_format_null_as_default 1 \
                 --input_format_tsv_allow_variable_number_of_columns 1 \
                 --param_cycle "$cycle" \
                 --query "$(cat "$DATASET_DIR/select/$table.sql") FORMAT Native" \
             | ch --query "INSERT INTO \`$DB\`.\`$stage\` FORMAT Native"; then
            rm -rf "$dir"
            ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$stage\`"
            die "$kind $cycle: the load failed"
        fi
        after="$(ch_query "SELECT count() FROM \`$DB\`.\`$stage\`")"
        got=$((after - before))
        rm -rf "$dir"
        if [ "$got" != "$lines" ]; then
            ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$stage\`"
            die "$kind $cycle: the file has $lines rows and $got were inserted"
        fi
        cycles_loaded=$((cycles_loaded + 1))
        log "$kind $cycle: $got rows"
    done < <(fec_cycles)

    total="$(ch_query "SELECT count() FROM \`$DB\`.\`$stage\`")"
    if [ "${total:-0}" -eq 0 ]; then
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$stage\`"
        die "$kind: $cycles_loaded cycle(s) fetched and nothing loaded"
    fi
    replace_from_staging "$table" "$stage"
    ch_query "INSERT INTO \`$DB\`.fec_files (cycle, kind, rows_loaded)
              SELECT cycle, '$kind', count() FROM \`$DB\`.\`$table\` GROUP BY cycle"
    log "$table: $total rows from $cycles_loaded cycle(s)"
}

# fec_load - every kind. FEC_ONLY restricts it.
fec_load() {
    local kind table prefix
    while read -r kind table prefix; do
        [ -n "$table" ] || continue
        if [ -n "${FEC_ONLY:-}" ]; then grep -qw -- "$kind" <<<"$FEC_ONLY" || continue; fi
        fec_kind "$kind" "$table" "$prefix"
    done < <(fec_kinds)
}
