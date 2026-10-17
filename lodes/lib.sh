# LEHD LODES: where every job in America is worked and where the person holding it lives.
# https://lehd.ces.census.gov/data/lodes/
#
# The Longitudinal Employer-Household Dynamics program links state unemployment-insurance wage
# records to the Census Bureau's business register, so it sees almost every job in the country at
# both ends. The published files aggregate that to census blocks: 2002 to 2023, 8.2 million
# blocks, roughly three billion origin-destination pairs. No key, no registration, plain gzipped
# CSV over HTTPS.
#
# VERSION 8, WHICH MEANS 2020 BLOCKS THROUGHOUT. LEHD restates its whole history on each decennial
# geography; LODES7 is the same jobs on 2010 blocks. Loading both would be two incompatible
# geographies in one table, so this takes LODES8 only and the crosswalk is the 2020 one.
#
# JT00 ONLY. The files come in six job types - JT00 all jobs, JT01 primary jobs, JT02 all private,
# JT03 private primary, JT04 all federal, JT05 federal primary - and they are nested, not
# disjoint. JT00 is the total and the rest are subsets of it, so loading more than one would put
# the same job in the table several times with nothing to tell them apart. Likewise the S*/C*
# segment files (SA01, SE02, ...) are subsets whose contents are already columns of the S000/C000
# file, so only the totals files are read.
#
# MAIN AND AUX. The OD files are organised by the state a job is worked in. `main` is the pairs
# whose worker also lives in that state, `aux` the pairs whose worker lives elsewhere. They are
# complements: the union over all states is every job exactly once, and neither contains the
# other. Both are loaded and `part` says which.
#
# THE CROSSWALK IS THE NATIONAL FILE. LEHD publishes one per state and one for the country; they
# hold the same rows, so only us_xwalk is read and a block appears once.

LODES_BASE="${LODES_BASE:-https://lehd.ces.census.gov/data/lodes/LODES8}"
LODES_JOBS="${LODES_JOBS:-4}"
LODES_JT="${LODES_JT:-JT00}"

# lodes_states - the state directories the server lists, minus 'us', which holds only the national
# crosswalk and no job files. Read from the server rather than written here so that a state
# appearing or disappearing is followed.
lodes_states() {
    local idx="$WORK_DIR/index.html"
    [ -s "$idx" ] || fetch "$LODES_BASE/" "$idx" || die "could not list $LODES_BASE"
    grep -oE 'href="[a-z]{2}/"' "$idx" | sed 's|href="||; s|/"||' | grep -vx us | sort -u
}

# lodes_years <state> <dataset> - the years published for this state and dataset.
lodes_years() {
    local st="$1" ds="$2"
    local idx="$WORK_DIR/index-$st-$ds.html"
    [ -s "$idx" ] || fetch "$LODES_BASE/$st/$ds/" "$idx" || return 1
    grep -oE "${st}_${ds}_[A-Za-z0-9]+_${LODES_JT}_[0-9]{4}\.csv\.gz" "$idx" \
        | grep -oE '[0-9]{4}\.csv\.gz$' | cut -d. -f1 | sort -u
}

# lodes_url <dataset> <state> <part> <year>
lodes_url() {
    case "$1" in
        od)  echo "$LODES_BASE/$2/od/$2_od_$3_${LODES_JT}_$4.csv.gz" ;;
        rac) echo "$LODES_BASE/$2/rac/$2_rac_S000_${LODES_JT}_$4.csv.gz" ;;
        wac) echo "$LODES_BASE/$2/wac/$2_wac_S000_${LODES_JT}_$4.csv.gz" ;;
        *) die "unknown dataset $1" ;;
    esac
}

# lodes_select <dataset> <state> <part> <year> <csv path>
#
# The geocodes are 15-digit block GEOIDs with a leading zero for the first dozen states, so they
# are read as strings and converted: toUInt64OrZero drops the zero, which is what the column
# wants - see lodes_od.sql for why a number rather than a FixedString(15).
#
# Every count column is read positionally through the file's own header. LEHD has added columns
# before (the 2020-vintage crosswalk gained congressional districts), and a loader that matched by
# position alone would silently shift if it happened again; CSVWithNames matches by name and the
# header check below fails on anything unexpected.
lodes_select() {
    local ds="$1" st="$2" part="$3" year="$4" csv="$5"
    local keycol prefix
    case "$ds" in
        od)  keycol="w_geocode" ;;
        rac) keycol="h_geocode" ;;
        wac) keycol="w_geocode" ;;
    esac
    # The length filter goes in the INNER query, before the geocode is converted. Aliasing
    # toUInt64OrZero(w_geocode) back onto `w_geocode` shadows the source column, so a WHERE beside
    # it would hand length() a UInt64 and fail - the same trap openalex documents for extract().
    {
        printf 'SELECT %s AS year, %s AS state,\n' "$year" "'$st'"
        [ "$ds" = od ] && printf '       %s AS part,\n' "'$part'"
        if [ "$ds" = od ]; then
            printf '       toUInt64OrZero(w_geocode) AS w_geocode, toUInt64OrZero(h_geocode) AS h_geocode,\n'
        else
            printf '       toUInt64OrZero(%s) AS %s,\n' "$keycol" "$keycol"
        fi
        local col first=1
        for col in $(head -1 "$csv" | tr -d '"\r' | tr ',' ' '); do
            case "$col" in w_geocode|h_geocode|createdate) continue ;; esac
            [ "$first" = 1 ] || printf ',\n'
            printf '       toUInt32OrZero(`%s`) AS `%s`' "$col" "$col"; first=0
        done
        printf '\n'
        printf "FROM (SELECT * FROM file('%s', CSVWithNames, '%s')\n" "$csv" "$(lodes_structure "$csv")"
        printf '      WHERE length(%s) = 15' "$keycol"
        [ "$ds" = od ] && printf ' AND length(h_geocode) = 15'
        printf ')\n'
    }
}

# lodes_structure <csv> - every column as a String.
#
# Not inference. The counts are small integers and the geocodes are fifteen digits, so inference
# guesses Int64 for one and Int64 for the other and is right by luck; what it is not right about
# is a column of zeros, which it will happily call Int8 and then fail on the first large value
# several million rows in. Declaring strings and converting is immune to the sample it happened
# to read.
lodes_structure() {
    local col first=1
    for col in $(head -1 "$1" | tr -d '"\r' | tr ',' ' '); do
        [ "$first" = 1 ] || printf ', '
        printf '`%s` String' "$col"; first=0
    done
}

# lodes_check_header <dataset> <csv> - the columns must be exactly the ones the table has.
#
# LEHD does change these files: the crosswalk gained congressional districts for the 119th
# Congress, and the WAC file gained firm age and size in LODES7.3. A new column is a new fact and
# should stop the load so that it can be given a home, rather than being dropped into a filter.
lodes_check_header() {
    local ds="$1" csv="$2" col unknown="" known
    case "$ds" in
        od)  known=" w_geocode h_geocode createdate S000 SA01 SA02 SA03 SE01 SE02 SE03 SI01 SI02 SI03 " ;;
        rac) known=" h_geocode createdate $LODES_RAC_COLS " ;;
        wac) known=" w_geocode createdate $LODES_WAC_COLS " ;;
    esac
    for col in $(head -1 "$csv" | tr -d '"\r' | tr ',' ' '); do
        case "$known" in *" $col "*) ;; *) unknown="$unknown $col" ;; esac
    done
    [ -z "$unknown" ] || die "$ds: the published file has columns this loader does not know:$unknown"
}

LODES_RAC_COLS="C000 CA01 CA02 CA03 CE01 CE02 CE03 CNS01 CNS02 CNS03 CNS04 CNS05 CNS06 CNS07 \
CNS08 CNS09 CNS10 CNS11 CNS12 CNS13 CNS14 CNS15 CNS16 CNS17 CNS18 CNS19 CNS20 CR01 CR02 CR03 \
CR04 CR05 CR07 CT01 CT02 CD01 CD02 CD03 CD04 CS01 CS02"
LODES_WAC_COLS="$LODES_RAC_COLS CFA01 CFA02 CFA03 CFA04 CFA05 CFS01 CFS02 CFS03 CFS04 CFS05"

# lodes_note <dataset> <state> <part> <year> <rows> <source_rows> <bytes> <createdate>
lodes_note() {
    ch_query "INSERT INTO \`$DB\`.lodes_files (dataset, state, part, year, rows, source_rows, bytes, createdate)
              VALUES ('$1', '$2', '$3', $4, $5, $6, $7, $8)" >/dev/null
}

# lodes_load <dataset> <state> <part> <year>
# One published file: fetched, unpacked, inserted, recorded. A failed insert undoes its own parts
# by name, so a retry cannot double them.
lodes_load() {
    local ds="$1" st="$2" part="$3" year="$4"
    # '-' is the units file's placeholder for "this series has no part"; see populate/run.sh.
    [ "$part" != - ] || part=""
    local tag="$ds/$st${part:+/$part}/$year"
    local url gz csv rows source_rows bytes createdate qid table
    case "$ds" in od) table=lodes_od ;; rac) table=lodes_rac ;; wac) table=lodes_wac ;; esac
    url="$(lodes_url "$ds" "$st" "$part" "$year")"
    gz="$WORK_DIR/$ds-$st-$part-$year.csv.gz"
    csv="${gz%.gz}"

    if ! FETCH_FORCE=1 fetch "$url" "$gz" 2>/dev/null; then
        # Not every state publishes every year of every series, and a missing aux file is normal
        # for a state nobody commutes into. Recorded as empty so it is not asked for again.
        lodes_note "$ds" "$st" "$part" "$year" 0 0 0 0
        rm -f "$gz"; return 0
    fi
    bytes="$(stat -c %s "$gz")"
    if ! gzip -dc "$gz" > "$csv" 2>/dev/null; then
        warn "$tag: did not unpack"; rm -f "$gz" "$csv"; return 1
    fi
    rm -f "$gz"
    source_rows=$(( $(wc -l < "$csv") - 1 ))
    if [ "$source_rows" -le 0 ]; then
        lodes_note "$ds" "$st" "$part" "$year" 0 0 "$bytes" 0
        rm -f "$csv"; return 0
    fi
    lodes_check_header "$ds" "$csv"
    # LEHD's own vintage stamp, the same on every row of a file.
    createdate="$(sed -n '2p' "$csv" | awk -F, '{print $NF}' | tr -cd '0-9')"

    qid="lodes-$ds-$st-$part-$year-$(date -u +%s)"
    if ! INSERT_QUERY_ID="$qid" ch_insert_local "$table" "$(lodes_select "$ds" "$st" "$part" "$year" "$csv")" \
            --max_memory_usage 20000000000; then
        warn "$tag: the insert failed"
        drop_parts_of "$table" "$qid"
        rm -f "$csv"; return 1
    fi
    rm -f "$csv"
    rows="$(inserted_rows "$qid")"
    if [ "${rows:-0}" = 0 ]; then
        warn "$tag: the insert wrote no rows from $source_rows line(s); not recording it"
        drop_parts_of "$table" "$qid"; return 1
    fi
    # A geocode that is not fifteen digits is dropped by the select; more than a handful means the
    # file is not what it was.
    if [ "$(( (source_rows - rows) * 1000 ))" -gt "$source_rows" ]; then
        warn "$tag: $((source_rows - rows)) of $source_rows rows had an unusable geocode"
        drop_parts_of "$table" "$qid"; return 1
    fi
    lodes_note "$ds" "$st" "$part" "$year" "$rows" "$source_rows" "$bytes" "${createdate:-0}"
    log "$tag: $(printf "%'d" "$rows") rows"
}

# lodes_load_xwalk - the national block crosswalk, replaced whole. 8.2 million rows, one file.
lodes_load_xwalk() {
    local url="$LODES_BASE/us/us_xwalk.csv.gz"
    local gz="$WORK_DIR/us_xwalk.csv.gz" csv="$WORK_DIR/us_xwalk.csv"
    FETCH_FORCE=1 fetch "$url" "$gz" || die "the crosswalk could not be downloaded"
    local bytes; bytes="$(stat -c %s "$gz")"
    gzip -dc "$gz" > "$csv" || die "the crosswalk did not unpack"
    rm -f "$gz"
    local source_rows; source_rows=$(( $(wc -l < "$csv") - 1 ))

    local col first=1 sel=""
    sel="SELECT toUInt64OrZero(tabblk2020) AS tabblk2020"
    for col in $(head -1 "$csv" | tr -d '"\r' | tr ',' ' '); do
        case "$col" in tabblk2020|createdate) continue ;; esac
        case "$col" in
            blklatdd|blklondd) sel="$sel, toFloat64OrZero(\`$col\`) AS \`$col\`" ;;
            *) sel="$sel, \`$col\`" ;;
        esac
    done
    # Same shadowing trap as lodes_select: filter on the string before converting it.
    sel="$sel FROM (SELECT * FROM file('$csv', CSVWithNames, '$(lodes_structure "$csv")')
                    WHERE length(tabblk2020) = 15)"

    local s qid rows
    s="$(create_staging lodes_xwalk)"
    qid="lodes-xwalk-$(date -u +%s)"
    if ! INSERT_QUERY_ID="$qid" ch_insert_local "$s" "$sel" --max_memory_usage 20000000000; then
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"; rm -f "$csv"; die "the crosswalk insert failed"
    fi
    rm -f "$csv"
    rows="$(inserted_rows "$qid")"
    [ "${rows:-0}" -gt 8000000 ] || {
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"
        die "only ${rows:-0} blocks from $source_rows lines; the United States has 8.2 million"; }
    replace_from_staging lodes_xwalk "$s"
    lodes_note xwalk us '' 0 "$rows" "$source_rows" "$bytes" 0
    log "crosswalk: $(printf "%'d" "$rows") blocks"
}
