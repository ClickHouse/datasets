# ACS Public Use Microdata Sample. https://www2.census.gov/programs-surveys/acs/data/pums/
#
# The American Community Survey asks about 3.5 million addresses a year and PUMS is the answer
# sheets, deidentified: one record per person and one per housing unit, three hundred columns
# wide. It is the largest individual-level survey microdata any government publishes for free
# download, and almost every statistic about Americans is ultimately computed from it.
#
# WHAT IS LOADED, AND WHY NOT MORE. 1-year files for 2017 onwards, plus the newest 5-year. Two
# boundaries, both deliberate:
#
#   - 2017 is where the Census Bureau's MACHINE-READABLE data dictionary starts. Before that the
#     dictionaries are PDFs, and typing three hundred columns a vintage by reading a PDF is how
#     you get a table that is wrong in a way nobody notices. The older files are on the same
#     server and anyone who wants them has the loader.
#   - The 5-year files OVERLAP EACH OTHER. The 2024 5-year covers 2020-2024 and the 2023 5-year
#     covers 2019-2023, so four fifths of their respondents are the same people. Loading every
#     vintage would multiply the population by five. One 5-year file is loaded - the newest - and
#     the README says not to mix it with the 1-year files either.
#
# 2020 HAS NO 1-YEAR FILE. The Bureau did not release standard 2020 1-year estimates: pandemic
# disruption to data collection made them unfit to publish. The gap is real and the loader skips
# it rather than failing.
#
# THE SCHEMA DRIFTS AND IS NOT HARMONISED. ST became STATE in 2023, RELP became RELSHIPP in 2019,
# JWTR became JWTRNS, ACCESS became ACCESSINET, MLPI and MLPK merged into MLPIK. Only ST/STATE is
# reconciled, into the derived `state` column, because it is a pure rename with identical codes
# and it is the key every query needs. The rest are NOT merged, because the code lists changed
# along with the names - RELSHIPP's categories are not RELP's - and silently unioning two
# different code systems is worse than making a reader look them up. acs_pums_variables says
# which vintage has which.

PUMS_BASE="${PUMS_BASE:-https://www2.census.gov/programs-surveys/acs/data/pums}"
PUMS_DICT_BASE="${PUMS_DICT_BASE:-https://www2.census.gov/programs-surveys/acs/tech_docs/pums/data_dict}"
PUMS_JOBS="${PUMS_JOBS:-3}"
PUMS_FROM_VINTAGE="${PUMS_FROM_VINTAGE:-2017}"

# The 52 file-name codes: fifty states, the District of Columbia and Puerto Rico.
PUMS_STATES="al ak az ar ca co ct de dc fl ga hi id il in ia ks ky la me md ma mi mn ms mo mt ne \
nv nh nj nm ny nc nd oh ok or pa ri sc sd tn tx ut vt va wa wv wi wy pr"

# pums_vintages - the vintages on the server, newest last.
pums_vintages() {
    local idx="$WORK_DIR/index.html"
    [ -s "$idx" ] || fetch "$PUMS_BASE/" "$idx" || die "could not list $PUMS_BASE"
    grep -oE 'href="(19|20)[0-9]{2}/"' "$idx" | grep -oE '[0-9]{4}' | sort -u
}

# pums_url <vintage> <period> <record type> <state>
pums_url() {
    local rt; case "$3" in person) rt=p ;; household) rt=h ;; esac
    echo "$PUMS_BASE/$1/$2/csv_$rt$4.zip"
}

# pums_dict_url <vintage> <period> - the dictionary that describes a file.
#
# A 1-year file is described by its own year's dictionary; a 5-year file by the multi-year one
# covering its span, which the Bureau names by the span rather than the vintage.
pums_dict_url() {
    if [ "$2" = 5-Year ]; then
        echo "$PUMS_DICT_BASE/PUMS_Data_Dictionary_$(( $1 - 4 ))-$1.csv"
    else
        echo "$PUMS_DICT_BASE/PUMS_Data_Dictionary_$1.csv"
    fi
}

# pums_load_dict <vintage> <period>
# The Bureau's own data dictionary, into acs_pums_variables and acs_pums_labels.
#
# Two record shapes in one CSV: NAME rows declare a variable, VAL rows give a code and its
# meaning. A VAL whose low and high ends differ is a RANGE - income from 0 to 999999 - rather
# than a category, and conflating the two would let a join on a code match a bucket boundary.
#
# Which record type a variable belongs to is not in the dictionary; it is in the files. So this
# writes the dictionary with the record type left to the caller, which knows.
pums_load_dict() {
    local vintage="$1" period="$2"
    local url; url="$(pums_dict_url "$vintage" "$period")"
    local csv="$WORK_DIR/dict-$vintage-$period.csv"
    [ -s "$csv" ] || fetch "$url" "$csv" || { warn "$vintage/$period: no data dictionary at $url"; return 1; }
    echo "$csv"
}

# pums_write_dict <vintage> <period> <dict csv> <person header> <household header>
# Turns the dictionary into the two reference tables, using the observed headers to say which
# record type each variable belongs to. A variable in neither header is in the dictionary and not
# in the data, which happens, and is skipped rather than invented.
pums_write_dict() {
    local vintage="$1" period="$2" csv="$3" phdr="$4" hhdr="$5"
    local vtsv="$WORK_DIR/vars-$vintage-$period.tsv" ltsv="$WORK_DIR/labels-$vintage-$period.tsv"
    python3 - "$csv" "$phdr" "$hhdr" "$vintage" "$period" "$vtsv" "$ltsv" <<'PY'
import csv, sys
dict_csv, phdr, hhdr, vintage, period, vout, lout = sys.argv[1:8]
pcols = set(open(phdr).read().strip().split(','))
hcols = set(open(hhdr).read().strip().split(','))

def rts(name):
    out = []
    if name in pcols: out.append('person')
    if name in hcols: out.append('household')
    return out

def esc(s):
    return str(s).replace('\\', '\\\\').replace('\t', ' ').replace('\n', ' ').replace('\r', '')

nv = nl = 0
with open(dict_csv, newline='', encoding='latin-1') as f, \
     open(vout, 'w') as fv, open(lout, 'w') as fl:
    for row in csv.reader(f):
        if not row:
            continue
        if row[0] == 'NAME' and len(row) >= 5:
            for rt in rts(row[1]):
                fv.write('\t'.join(map(esc, [vintage, period, rt, row[1], row[2], row[3], row[4]])) + '\n')
                nv += 1
        elif row[0] == 'VAL' and len(row) >= 7:
            lo, hi, label = row[4], row[5], row[6]
            for rt in rts(row[1]):
                fl.write('\t'.join(map(esc, [vintage, period, rt, row[1], lo, hi,
                                             '0' if lo == hi else '1', label])) + '\n')
                nl += 1
sys.stderr.write('variables=%d labels=%d\n' % (nv, nl))
PY
    [ -s "$vtsv" ] || return 1
    ch --query "INSERT INTO \`$DB\`.acs_pums_variables
                (vintage, period, record_type, name, kind, length, description) FORMAT TSV" < "$vtsv"
    ch --query "INSERT INTO \`$DB\`.acs_pums_labels
                (vintage, period, record_type, name, lo, hi, is_range, label) FORMAT TSV" < "$ltsv"
    rm -f "$vtsv" "$ltsv"
}

# pums_structure <csv> - every column of the file as a String.
#
# Not inference. Three hundred columns of one- and two-character codes are exactly what schema
# inference gets wrong: a column of '01'..'09' looks like an integer until the row with 'bb' in
# it, and a column that is empty for the first ten thousand rows is typed Nothing. Everything is
# read as a String and converted by the target table's own types.
pums_structure() {
    local col first=1
    for col in $(head -1 "$1" | tr -d '"\r' | tr ',' ' '); do
        [ "$first" = 1 ] || printf ', '
        printf '`%s` String' "$col"; first=0
    done
}

# pums_select <vintage> <period> <record type> <csv> - the file, shaped for the table.
#
# Only the columns the table has, which is the union across the loaded vintages: a column this
# vintage does not publish is simply not in the INSERT's column list, and the table's default
# fills it. That is why the insert names its columns rather than relying on position.
pums_select() {
    local vintage="$1" period="$2" rt="$3" csv="$4"
    local statecol; statecol="$(pums_state_column "$csv")"
    {
        printf "SELECT %s AS vintage, '%s' AS period, \`%s\` AS state" "$vintage" "$period" "$statecol"
        local col
        for col in $(head -1 "$csv" | tr -d '"\r' | tr ',' ' '); do
            printf ', `%s`' "$col"
        done
        printf "\nFROM file('%s', CSVWithNames, '%s')\n" "$csv" "$(pums_structure "$csv")"
    }
}

# pums_columns <vintage> <period> <record type> <csv> - the INSERT column list.
pums_columns() {
    local csv="$4" col out="vintage, period, state"
    for col in $(head -1 "$csv" | tr -d '"\r' | tr ',' ' '); do
        out="$out, \`$col\`"
    done
    echo "$out"
}

# pums_state_column <csv> - ST through 2022, STATE from 2023. A pure rename; see lib header.
pums_state_column() {
    if head -1 "$1" | tr ',' '\n' | tr -d '"\r' | grep -qx STATE; then echo STATE; else echo ST; fi
}

# pums_note <vintage> <period> <record type> <state> <rows> <source_rows> <columns> <bytes>
pums_note() {
    ch_query "INSERT INTO \`$DB\`.acs_pums_files
              (vintage, period, record_type, state, rows, source_rows, columns, bytes)
              VALUES ($1, '$2', '$3', '$4', $5, $6, $7, $8)" >/dev/null
}

# pums_staging <table> <tag> - a staging table whose name nobody else will use.
#
# lib/common.sh's create_staging names it `<table>_staging`, which is exactly one name per table -
# fine for a loader that runs one worker per table, and a collision for this one, which runs
# three. Two workers loading two states of the same vintage would drop each other's staging table
# halfway through, which is what four simultaneous "the insert failed" warnings turned out to be.
pums_staging() {
    local t="$1" tag="$2"
    local s="${t}_staging_$(printf '%s' "$tag" | tr -c 'a-zA-Z0-9' '_')"
    ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"
    ch_query "CREATE TABLE \`$DB\`.\`$s\` AS \`$DB\`.\`$t\`"
    echo "$s"
}

# pums_swap <table> <staging> - replace only the partitions the staging table holds.
# A unit of work is one (vintage, period, state) and the tables partition by exactly that, so this
# touches the one partition just loaded. It refuses if a unit ever produced more than one.
pums_swap() {
    local t="$1" s="$2" p parts
    compact_staging "$s"
    parts="$(ch_query "SELECT DISTINCT partition_id FROM system.parts
                       WHERE database = '$DB' AND table = '$s' AND active ORDER BY 1")"
    [ -n "$parts" ] || { ch_query "DROP TABLE \`$DB\`.\`$s\`"; return 1; }
    if [ "$(wc -l <<<"$parts")" != 1 ]; then
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"
        die "$t: one file produced $(wc -l <<<"$parts") partitions; refusing to swap"
    fi
    for p in $parts; do
        if ch_query "SELECT count() FROM system.parts WHERE database = '$DB' AND table = '$t'
                     AND active AND partition_id = '$p'" | grep -qv '^0$'; then
            ch_query "ALTER TABLE \`$DB\`.\`$t\` REPLACE PARTITION ID '$p' FROM \`$DB\`.\`$s\`"
        else
            ch_query "ALTER TABLE \`$DB\`.\`$s\` MOVE PARTITION ID '$p' TO TABLE \`$DB\`.\`$t\`"
        fi
    done
    ch_query "DROP TABLE \`$DB\`.\`$s\`"
}

# pums_load <vintage> <period> <record type> <state>
pums_load() {
    local vintage="$1" period="$2" rt="$3" st="$4"
    local tag="$vintage/$period/$rt/$st"
    local table="acs_pums_$rt"
    local url zip dir csv rows source_rows ncol bytes qid s
    url="$(pums_url "$vintage" "$period" "$rt" "$st")"
    zip="$WORK_DIR/$vintage-$period-$rt-$st.zip"
    dir="$WORK_DIR/$vintage-$period-$rt-$st"

    if ! FETCH_FORCE=1 fetch "$url" "$zip" 2>/dev/null; then
        pums_note "$vintage" "$period" "$rt" "$st" 0 0 0 0
        rm -f "$zip"; return 0
    fi
    bytes="$(stat -c %s "$zip")"
    rm -rf "$dir"; mkdir -p "$dir"
    if ! unzip -o -q -j "$zip" '*.csv' -d "$dir" 2>/dev/null; then
        warn "$tag: did not unzip"; rm -rf "$dir" "$zip"; return 1
    fi
    rm -f "$zip"
    csv="$(find "$dir" -name '*.csv' | head -1)"
    [ -n "$csv" ] || { warn "$tag: no CSV in the archive"; rm -rf "$dir"; return 1; }
    source_rows=$(( $(wc -l < "$csv") - 1 ))
    ncol="$(head -1 "$csv" | tr ',' '\n' | wc -l)"
    if [ "$source_rows" -le 0 ]; then
        pums_note "$vintage" "$period" "$rt" "$st" 0 0 "$ncol" "$bytes"
        rm -rf "$dir"; return 0
    fi

    s="$(pums_staging "$table" "$vintage-$period-$st")"
    qid="pums-$vintage-$period-$rt-$st-$(date -u +%s)"
    if ! clickhouse local --query "$(pums_select "$vintage" "$period" "$rt" "$csv") FORMAT Native" \
         | ch --query_id "$qid" --query \
             "INSERT INTO \`$DB\`.\`$s\` ($(pums_columns "$vintage" "$period" "$rt" "$csv")) FORMAT Native"; then
        warn "$tag: the insert failed"
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"; rm -rf "$dir"; return 1
    fi
    rm -rf "$dir"
    rows="$(inserted_rows "$qid")"
    if [ "${rows:-0}" != "$source_rows" ]; then
        warn "$tag: $rows rows from $source_rows lines; not swapping it in"
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"; return 1
    fi
    pums_swap "$table" "$s"
    pums_note "$vintage" "$period" "$rt" "$st" "$rows" "$source_rows" "$ncol" "$bytes"
    log "$tag: $(printf "%'d" "$rows") rows, $ncol columns"
}
