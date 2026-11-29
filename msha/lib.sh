# MSHA Open Government Data - every data set the Mine Safety and Health Administration publishes.
#
# https://arlweb.msha.gov/OpenGovernmentData/OGIMSHA.asp lists twenty zips under
# https://arlweb.msha.gov/OpenGovernmentData/DataSets/, each holding one pipe-delimited text file
# with a header line, and each with a definition file (table|column|type|length|description).
# MSHA regenerates all of them every Friday as complete replacements. 620 MB of zips, 5.5 GB
# unpacked, about 18 million rows. US federal government work, public domain.
#
# The traps, all measured on the files of 2026-11-27:
#
# 1. The quoting is not CSV. Text fields are wrapped in double quotes, numbers and empties are
#    not, and a double quote *inside* a text field is not doubled: Mines.txt has a direction
#    ending `...to plant""|"Good Year"`. A CSV reader takes that "" as an escaped quote, runs on
#    into the next field and comes out one field short; Python's csv module did exactly that. And
#    a bare split on | is wrong too, because a quoted field can contain a pipe (three rows of
#    ContractorProdQuarterly.txt). The rule that parses every line of every file: a quoted field
#    runs to the first `"|` (or `"` at the end of the line), an unquoted one to the next `|`.
#    That is MSHA_FIELD_RE below. A line that does not come out with the header's field count is
#    malformed; there are none today, and more than a handful refuses the load.
#
# 2. The encoding is per line. Most lines are ASCII or UTF-8; 1,429 lines across thirteen files
#    are Windows-1252 instead ("Cantera Hipódromo" as 0xF3, an en dash as 0x96). No line mixes
#    the two (checked byte by byte), so a line that is not valid UTF-8 is converted from
#    Windows-1252 as a whole, before it is split - RE2 will not match `.` across an invalid byte,
#    so the split itself depends on this. Mines.txt also carries some double-encoded UTF-8
#    ("Ã‚Â°") that is valid UTF-8 and is left exactly as MSHA wrote it. A 0xBF ("¿") standing in
#    for an apostrophe ("J&J¿S Stone") is likewise MSHA's, not ours.
#
# 3. The headers drift from the definition files. Nine of the twenty headers name columns that
#    their definition files do not: Inspections' SUM(TOTAL_INSP_HOURS), CoalDustSamples' CASS_NUM
#    for CASSETTE_NO and twenty more like it, MinesProdYearly's C_M_IND, a NoiseSamples column
#    defined as "CALIBRATION AFTER" with a space, and ContestedViolations has a column
#    (ISSUING_FIELD_OFFICE) with no definition at all. So the column list is the file's header,
#    recorded in layouts.tsv (table, header name, column, type, definition type), and each column
#    is found in the file by its header name at load time. A header that gains, loses or renames a
#    column refuses the load for that table, naming the difference: a new column is a reason to
#    edit layouts.tsv and the .sql, not to be dropped in silence.
#
# 4. The types in the definition files are Oracle's (VARCHAR2, NUMBER, DATE) and not always the
#    data's: penalty points are VARCHAR2 and always integers, concentrations VARCHAR2 and decimal,
#    and every identifier (mine id '0100003', document numbers) has to stay a string for its
#    leading zero. layouts.tsv's types were chosen from a full profile of every value; before each
#    insert every typed column is checked to convert, and more than 0.1% failures in any column
#    refuses the load (a column that has shifted fails 100%).
#
# 5. 107(a)OrdersIssued.csv inside OrdersIssued.zip is an Excel report, not a data set: "sep=|"
#    and a title on its first line (separated by a lone CR), a "Data as of" line, then a header of
#    display names ("Violation No."), and identifiers prefixed with a tab inside the quotes. The
#    header line is found by content, and every field is trimmed of spaces and tabs.

MSHA_BASE="${MSHA_BASE:-https://arlweb.msha.gov/OpenGovernmentData/DataSets}"
MSHA_LAYOUTS="$DATASET_DIR/layouts.tsv"

# The data sets: table, zip. The order is smallest first, so a smoke test of the first few is
# cheap. DustData-1986-2016.zip is linked from a commented-out block of the page and answers 404;
# it is not published.
MSHA_SETS="
area_samples AreaSamples
orders_107a OrdersIssued
conferences Conferences
address_of_record AddressofRecord
contractor_prod_yearly ContractorProdYearly
controller_operator_history ControllerOperatorHistory
personal_health_samples PersonalHealthSamples
noise_samples NoiseSamples
mines_prod_yearly MinesProdYearly
mines Mines
quartz_samples QuartzSamples
contractor_prod_quarterly ContractorProdQuarterly
civil_penalty_dockets CivilPenaltyDocketsDecisions
contested_violations ContestedViolations
accidents Accidents
mines_prod_quarterly MinesProdQuarterly
inspections Inspections
coal_dust_samples CoalDustSamples
assessed_violations AssessedViolations
violations Violations
"

# A field: quoted up to the first `"|`, or unquoted up to the next `|`. Applied to the line with a
# `|` appended, so the last field ends like every other. extractAllGroupsHorizontal returns the
# two groups as two arrays, and exactly one of them is non-empty for any field, so a||b is the
# field. Backslashes doubled for the SQL string literal.
MSHA_FIELD_RE='"(.*?)"\\||([^|]*)\\|'

msha_all_tables() { awk 'NF == 2 { print $1 }' <<<"$MSHA_SETS"; }
msha_zip_of() { awk -v t="$1" 'NF == 2 && $1 == t { print $2 }' <<<"$MSHA_SETS"; }
# layouts.tsv: table, header, column, type, definition type
msha_layout() { awk -F'\t' -v t="$1" '$1 == t' "$MSHA_LAYOUTS"; }

# msha_lines_sql <data file> <field count> - one row per data line: the fields (f), whether the
# line parsed to the right number of them (ok), and whether it was UTF-8 to begin with (utf8).
msha_lines_sql() {
    printf "SELECT arrayMap((a, b) -> a || b, x[1], x[2]) AS f, length(f) = %s AS ok, utf8 FROM (
        SELECT extractAllGroupsHorizontal(l || '|', '%s') AS x, utf8 FROM (
            SELECT isValidUTF8(l0) AS utf8, if(utf8, l0, convertCharset(l0, 'windows-1252', 'UTF-8')) AS l
            FROM (SELECT trimRight(line, '\\\\r') AS l0 FROM file('%s', LineAsString)) WHERE l0 != ''))" \
        "$2" "$MSHA_FIELD_RE" "$1"
}

# msha_value <raw expression> - the field, trimmed of spaces and tabs.
msha_value() { printf "trim(BOTH ' \\\\t' FROM %s)" "$1"; }

# msha_date <expression> - "M/D/YYYY" or "MM/DD/YYYY" to a Date32, or NULL. A round trip through
# the ISO form refuses a day that does not exist (02/30 would otherwise roll into March).
msha_date() {
    local e="$1" iso
    iso="concat(splitByChar('/', $e)[3], '-', leftPad(splitByChar('/', $e)[1], 2, '0'), '-', leftPad(splitByChar('/', $e)[2], 2, '0'))"
    printf "if(match(%s, '^[0-9]{1,2}/[0-9]{1,2}/[0-9]{4}\$') AND toString(toDate32OrNull(%s)) = %s, toDate32OrNull(%s), NULL)" "$e" "$iso" "$iso" "$iso"
}

# msha_convert <type> <trimmed expression>
msha_convert() {
    case "$1" in
        'Nullable(Int32)')  printf "toInt32OrNull(%s)" "$2" ;;
        'Nullable(Int64)')  printf "toInt64OrNull(%s)" "$2" ;;
        'Nullable(Float64)') printf "toFloat64OrNull(%s)" "$2" ;;
        'Nullable(Date32)') msha_date "$2" ;;
        String|'LowCardinality(String)') printf "%s" "$2" ;;
        *) die "no conversion for type $1" ;;
    esac
}

# msha_header <file> <table> - prints "<line number>\t<cleaned header fields joined by TAB>" for the
# header line: the first of the first ten lines in which most fields are header names this table
# knows. Fields are cleaned of quotes, CR, tabs and surrounding spaces.
msha_header() {
    local file="$1" t="$2"
    head -n 10 "$file" | tr -d '\r' | awk -F'|' -v known="$(msha_layout "$t" | cut -f2 | paste -sd'|')" '
        BEGIN { n = split(known, k, "|"); for (i = 1; i <= n; i++) want[k[i]] = 1 }
        {
            hits = 0; out = ""
            for (i = 1; i <= NF; i++) {
                f = $i; gsub(/^[ \t"]+|[ \t"]+$/, "", f)
                if (f in want) hits++
                out = out (i > 1 ? "\t" : "") f
            }
            if (hits * 2 > n) { print NR "\t" out; exit }
        }'
}

# msha_load <table> - download the table's zip and replace the table with it, unless the ledger
# already has this exact zip.
msha_load() {
    local t="$1" zip url dest head lm sha bytes member members dir file hdr hline hfields
    local n spec expected missing extra name type pos cols=() checks=() raw conv
    local data lines malformed cp1252 bad s qid rows maxbad
    zip="$(msha_zip_of "$t")"; [ -n "$zip" ] || die "unknown MSHA table $t"
    url="$MSHA_BASE/$zip.zip"
    dest="$WORK_DIR/zips/$zip.zip"

    # Every set comes from the one host, so a set that cannot be downloaded means the host is
    # refusing or down, and the run stops here rather than walking the rest of the list.
    head="$(curl -fsSIL --max-time 120 "$url" 2>/dev/null)" || die "$t: HEAD $url failed; MSHA is not answering"
    lm="$(sed -n -E 's/^[Ll]ast-[Mm]odified: *(.*)/\1/p' <<<"$head" | tr -d '\r' | tail -n1)"
    fetch "$url" "$dest" || die "$t: could not download $url"
    sha="$(sha256sum "$dest" | cut -d' ' -f1)"
    bytes="$(stat -c %s "$dest")"
    if [ "${MSHA_FORCE:-0}" != 1 ] && [ "$(ch_query "SELECT count() FROM \`$DB\`.msha_files FINAL
                                                    WHERE table_name = '$t' AND zip_sha256 = '$sha'")" != 0 ]; then
        log "$t: $zip.zip unchanged since it was loaded ($sha)"; return 0
    fi

    members="$(unzip -Z1 "$dest")" || die "$t: $zip.zip is not a readable zip"
    [ "$(wc -l <<<"$members")" = 1 ] || die "$t: $zip.zip holds $(wc -l <<<"$members") files, expected one: $members"
    member="$members"
    dir="$WORK_DIR/unpacked/$t"; rm -rf "$dir"; mkdir -p "$dir"
    unzip -o -q "$dest" -d "$dir" || die "$t: could not unpack $zip.zip"
    file="$dir/$member"; [ -s "$file" ] || die "$t: $member is empty"

    # The header, by content; then the exact comparison with layouts.tsv.
    hdr="$(msha_header "$file" "$t")"
    [ -n "$hdr" ] || die "$t: no header line in the first ten lines of $member matches layouts.tsv"
    hline="${hdr%%$'\t'*}"; hfields="${hdr#*$'\t'}"
    expected="$(msha_layout "$t" | cut -f2 | sort)"
    missing="$(comm -23 <(echo "$expected") <(tr '\t' '\n' <<<"$hfields" | sort) | paste -sd, -)"
    extra="$(comm -13 <(echo "$expected") <(tr '\t' '\n' <<<"$hfields" | sort) | paste -sd, -)"
    [ -z "$missing$extra" ] || die "$t: the header of $member has drifted from layouts.tsv - missing: [${missing}] new: [${extra}]; update layouts.tsv and msha_$t.sql"
    n="$(awk -F'\t' '{ print NF }' <<<"$hfields")"

    # The table's stored columns must be exactly layouts.tsv's: a column renamed in one and not
    # the other would otherwise load as its default (Native inserts match by name).
    spec="$(ch_query "SELECT name FROM system.columns WHERE database = '$DB' AND table = 'msha_$t' ORDER BY name")"
    [ "$spec" = "$(msha_layout "$t" | cut -f3 | sort)" ] || die "$t: msha_$t's columns are not layouts.tsv's"

    # The projection and the checks, column by column, positions from this file's header.
    while IFS=$'\t' read -r _ hname name type _; do
        pos="$(awk -F'\t' -v h="$hname" '{ for (i = 1; i <= NF; i++) if ($i == h) { print i; exit } }' <<<"$hfields")"
        [ -n "$pos" ] || die "$t: $hname not found in the header"
        raw="$(msha_value "f[$pos]")"
        conv="$(msha_convert "$type" "$raw")"
        cols+=("$conv AS \`$name\`")
        case "$type" in
            String|'LowCardinality(String)') ;;
            *) checks+=("tuple('$name', countIf($raw != '' AND ($conv) IS NULL), countIf($raw != ''))") ;;
        esac
    done < <(msha_layout "$t")

    # The data lines, without the header and whatever preamble came before it.
    data="$dir/data.txt"
    tail -n +"$((hline + 1))" "$file" > "$data"

    # One pass: lines, malformed lines, Windows-1252 lines, and every typed column that converts
    # badly in more than 0.1% of its values (and more than ten).
    read -r lines malformed cp1252 bad < <(ch_local --query "
        SELECT count(), countIf(NOT ok), countIf(NOT utf8),
               arrayStringConcat(arrayMap(p -> p.1 || '=' || toString(p.2) || '/' || toString(p.3),
                   arrayFilter(p -> p.2 > greatest(10, p.3 / 1000), [tuple('', 0, 0)$(printf ', %s' "${checks[@]}")])), ',')
        FROM ($(msha_lines_sql "$data" "$n"))
        FORMAT TSV" 2>&1) || die "$t: could not read $member"
    [ -n "$lines" ] && [ "$lines" -gt 0 ] 2>/dev/null || die "$t: $member has no data lines ($lines)"
    maxbad=$(( lines / 100000 > 10 ? lines / 100000 : 10 ))
    [ "$malformed" -le "$maxbad" ] || die "$t: $malformed of $lines lines in $member do not parse into $n fields; not loading it"
    [ -z "${bad:-}" ] || die "$t: columns of $member that do not convert to their types (failed/non-empty): $bad; not loading it"
    [ "$malformed" = 0 ] || warn "$t: $malformed malformed lines in $member skipped"
    if [ "${MSHA_CHECK_ONLY:-0}" = 1 ]; then
        log "$t: $lines lines, $malformed malformed, $cp1252 Windows-1252; every column converts (check only, nothing loaded)"
        rm -rf "$dir"; return 0
    fi

    s="$(create_staging "msha_$t")"
    qid="msha-$t-${sha:0:16}-$(date -u +%s)"
    INSERT_QUERY_ID="$qid" ch_insert_local "$s" \
        "SELECT $(IFS=,; echo "${cols[*]}") FROM ($(msha_lines_sql "$data" "$n")) WHERE ok" \
        --max_memory_usage 10000000000 \
        || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"; die "$t: the insert failed"; }
    rows="$(inserted_rows "$qid")"
    [ "$rows" = "$((lines - malformed))" ] || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"; die "$t: $((lines - malformed)) good lines, $rows inserted; not replacing the table"; }
    replace_from_staging "msha_$t" "$s"
    # After the swap: an interrupted run replaces the table again next time, which is harmless.
    ch_query "INSERT INTO \`$DB\`.msha_files
                  (table_name, zip_name, zip_sha256, zip_bytes, zip_last_modified, member_name, member_bytes,
                   lines, malformed, cp1252_lines, rows_loaded)
              VALUES ('$t', '$zip.zip', '$sha', $bytes, parseDateTimeBestEffortOrNull('$lm'), '${member//\'/\\\'}',
                      $(stat -c %s "$file"), $lines, $malformed, $cp1252, $rows)" >/dev/null
    rm -rf "$dir"
    log "$t: $(printf "%'d" "$rows") rows from $member ($cp1252 lines read as Windows-1252, $malformed malformed)"
}

# msha_load_all - every data set, or MSHA_TABLES="mines accidents" (smoke tests).
msha_load_all() {
    local t tables
    tables="${MSHA_TABLES:-$(msha_all_tables | tr '\n' ' ')}"
    [ -n "${tables// /}" ] || die "no MSHA tables to load"
    for t in $tables; do msha_load "$t"; done
    # The zips stay in $WORK_DIR/zips: fetch() compares Last-Modified and size against them, so a
    # week MSHA skipped costs a HEAD per file instead of 620 MB.
}
