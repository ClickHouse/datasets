# FAA Aircraft Registry - the Releasable Aircraft Database, rebuilt in full every day.
#
# https://registry.faa.gov/database/ReleasableAircraft.zip - a work of the US government, public
# domain (17 U.S.C. 105). Documentation: https://registry.faa.gov/database/ardata.pdf
#
# One 70 MB zip, refreshed nightly at 23:30 US Central, holding seven files: MASTER (every aircraft
# on the US civil register), DEREG (every registration ever cancelled), ACFTREF and ENGINE (the
# model code books), DEALER, DOCINDEX and RESERVED. The whole thing unpacks to 530 MB and every
# table here is a straight copy of one file, so a build reads all seven and replaces all seven
# tables; there is nothing to append and nothing to double.
#
# The files look like CSV and are not. They are fixed-width records with a comma in every gap,
# so the commas are decoration and the positions are the format:
#   - a field may itself contain a comma. DEREG has a city written "NASSAU, NP", which a CSV
#     reader splits into one column too many, shifting every later field of that row;
#   - a field may contain a double quote (the model BABY ACE "D", a nickname in a registrant's
#     name), which a CSV reader takes for the start of a quoted value and then reads to the next
#     quote, lines later;
#   - a few names are UTF-8 (one "ó", one "ª"), so positions are characters, not bytes.
# So every line is read whole (TSVRaw: no tabs occur, and nothing is unescaped) and cut at the
# documented positions with substringUTF8. Before anything is loaded, every line of every file
# is checked for its exact length and for a comma at every delimiter position; that is the check
# that a layout change upstream - ardata.pdf documents one in 2024, a column added to DOCINDEX -
# fails the build instead of shifting columns. The header of every file is compared verbatim too.
#
# The files carry a UTF-8 byte order mark and CRLF line ends; both are stripped.

FAA_ZIP_URL="${FAA_ZIP_URL:-https://registry.faa.gov/database/ReleasableAircraft.zip}"
# A descriptive User-Agent with a contact, as the rest of the collection sends.
FAA_UA="${FAA_UA:-ClickHouse public datasets (datasets@clickhouse.com)}"
# Lines that fail the layout check are skipped and counted, up to this many per file; more than
# that and the build stops, because it means the layout changed rather than that a record is odd.
FAA_MAX_BAD_LINES="${FAA_MAX_BAD_LINES:-20}"

# The seven files: <file> <table> <record length> <header, verbatim after the BOM>.
FAA_FILES="MASTER faa_aircraft 612
DEREG faa_deregistered 723
ACFTREF faa_aircraft_models 156
ENGINE faa_engines 47
DEALER faa_dealers 1465
DOCINDEX faa_documents 168
RESERVED faa_reserved 194"

faa_header() {
    case "$1" in
        MASTER)   echo 'N-NUMBER,SERIAL NUMBER,MFR MDL CODE,ENG MFR MDL,YEAR MFR,TYPE REGISTRANT,NAME,STREET,STREET2,CITY,STATE,ZIP CODE,REGION,COUNTY,COUNTRY,LAST ACTION DATE,CERT ISSUE DATE,CERTIFICATION,TYPE AIRCRAFT,TYPE ENGINE,STATUS CODE,MODE S CODE,FRACT OWNER,AIR WORTH DATE,OTHER NAMES(1),OTHER NAMES(2),OTHER NAMES(3),OTHER NAMES(4),OTHER NAMES(5),EXPIRATION DATE,UNIQUE ID,KIT MFR, KIT MODEL,MODE S CODE HEX,' ;;
        DEREG)    echo 'N-NUMBER,SERIAL-NUMBER,MFR-MDL-CODE,STATUS-CODE,NAME,STREET-MAIL,STREET2-MAIL,CITY-MAIL,STATE-ABBREV-MAIL,ZIP-CODE-MAIL,ENG-MFR-MDL,YEAR-MFR,CERTIFICATION,REGION,COUNTY-MAIL,COUNTRY-MAIL,AIR-WORTH-DATE,CANCEL-DATE,MODE-S-CODE,INDICATOR-GROUP,EXP-COUNTRY,LAST-ACT-DATE,CERT-ISSUE-DATE,STREET-PHYSICAL,STREET2-PHYSICAL,CITY-PHYSICAL,STATE-ABBREV-PHYSICAL,ZIP-CODE-PHYSICAL,COUNTY-PHYSICAL,COUNTRY-PHYSICAL,OTHER-NAMES(1),OTHER-NAMES(2),OTHER-NAMES(3),OTHER-NAMES(4),OTHER-NAMES(5),KIT MFR, KIT MODEL,MODE S CODE HEX,' ;;
        ACFTREF)  echo 'CODE,MFR,MODEL,TYPE-ACFT,TYPE-ENG,AC-CAT,BUILD-CERT-IND,NO-ENG,NO-SEATS,AC-WEIGHT,SPEED,TC-DATA-SHEET,TC-DATA-HOLDER,' ;;
        ENGINE)   echo 'CODE,MFR,MODEL,TYPE,HORSEPOWER,THRUST,' ;;
        DEALER)   printf 'CERTIFICATE-NUMBER,OWNERSHIP,CERTIFICATE-DATE,EXPIRATION-DATE,EXPIRATION-FLAG,CERTIFICATE-ISSUE-COUNT,NAME,STREET,STREET2,CITY,STATE-ABBREV,ZIP-CODE,OTHER-NAMES-COUNT,'
                  for i in $(seq 1 25); do printf 'OTHER-NAMES-%d,' "$i"; done; echo ;;
        DOCINDEX) echo 'TYPE-COLLATERAL,COLLATERAL,PARTY,DOC-ID,DRDATE,PROCESSING-DATE,CORR-DATE,CORR-ID,SERIAL-ID,DOC-TYPE,' ;;
        RESERVED) echo 'N-NUMBER,REGISTRANT,STREET,STREET2,CITY,STATE,ZIP CODE,RSV DATE,TR,EXP DATE,N-NUM-CHG,PURGE DATE,' ;;
        *) die "faa_header: unknown file $1" ;;
    esac
}

# faa_widths <file> - the field widths, in order; the record is these joined by commas plus a
# trailing comma. Taken from ardata.pdf and confirmed against every line of the 2026-11-10 files.
faa_widths() {
    case "$1" in
        MASTER)   echo '5 30 7 5 4 1 50 33 33 18 2 10 1 3 2 8 8 10 1 2 2 8 1 8 50 50 50 50 50 8 8 30 20 10' ;;
        DEREG)    echo '5 30 7 2 50 33 33 18 2 10 5 4 10 1 3 2 8 8 8 1 18 8 8 33 33 18 2 10 3 2 50 50 50 50 50 30 20 10' ;;
        ACFTREF)  echo '7 30 20 1 2 1 1 2 3 7 4 15 50' ;;
        ENGINE)   echo '5 10 13 2 5 6' ;;
        DEALER)   echo "7 1 8 8 1 4 50 33 33 18 2 10 2 $(printf '50 %.0s' $(seq 1 25))" ;;
        DOCINDEX) echo '1 37 50 12 8 8 8 1 30 3' ;;
        RESERVED) echo '5 50 33 33 18 2 10 8 2 8 5 8' ;;
        *) die "faa_widths: unknown file $1" ;;
    esac
}

# faa_layout_sql <file> - a SQL array of the 1-based positions where a comma must be, and the
# expected length of a line, as "<array>\t<length>".
faa_layout() {
    local pos=0 commas=() w
    for w in $(faa_widths "$1"); do
        pos=$((pos + w + 1))
        commas+=("$pos")
    done
    local IFS=,
    printf '[%s]\t%s\n' "${commas[*]}" "$pos"
}

# The line without its CR. (The byte order mark is on the header, which is skipped.)
FAA_LINE="trimRight(raw, '\\r')"

# faa_check_select <path> <file> - one row: lines, bad lines, and up to five bad line numbers.
faa_check_select() {
    local layout commas len
    layout="$(faa_layout "$2")"; commas="${layout%%$'\t'*}"; len="${layout##*$'\t'}"
    cat <<SQL
WITH $FAA_LINE AS line,
     lengthUTF8(line) = $len AND arrayAll(p -> substringUTF8(line, p, 1) = ',', $commas) AS ok
SELECT count() AS lines, countIf(NOT ok) AS bad, arraySlice(groupArrayIf(rowNumberInAllBlocks() + 2, NOT ok), 1, 5) AS sample
FROM file('$1', TSVRaw, 'raw String')
SETTINGS input_format_tsv_skip_first_lines = 1, input_format_tsv_crlf_end_of_line = 1, max_threads = 1
SQL
}

# f <n>: the n-th field of the line, trimmed. Uses the widths in FAA_W (set by faa_fields).
faa_fields() {
    local pos=1 i=0 w
    FAA_F=()
    for w in $(faa_widths "$1"); do
        i=$((i + 1))
        FAA_F[$i]="trimBoth(substringUTF8(line, $pos, $w))"
        pos=$((pos + w + 1))
    done
}
f() { printf '%s' "${FAA_F[$1]}"; }
# A YYYYMMDD date; blank or invalid is NULL. Date32, because the register reaches back to 1927.
d() { printf "toDate32(parseDateTime64InJodaSyntaxOrNull(%s, 'yyyyMMdd'))" "${FAA_F[$1]}"; }
# A number; blank is NULL.
n() { printf "to%sOrNull(%s)" "$2" "${FAA_F[$1]}"; }
# The non-empty ones of a run of name fields, as an array.
names() {
    local a=() i
    for ((i = $1; i <= $2; i++)); do a+=("${FAA_F[$i]}"); done
    local IFS=,
    printf "arrayFilter(x -> x != '', [%s])" "${a[*]}"
}

# The code books, from ardata.pdf. An unknown code is kept as itself rather than mapped to a
# default, so a new code shows up in the data instead of disappearing; the monitor watches for it.
REGISTRANT_TYPE="['1','2','3','4','5','7','8','9'], ['Individual','Partnership','Corporation','Co-Owned','Government','LLC','Non-Citizen Corporation','Non-Citizen Co-Owned']"
AIRCRAFT_TYPE="['1','2','3','4','5','6','7','8','9','H','O'], ['Glider','Balloon','Blimp/Dirigible','Fixed wing single engine','Fixed wing multi engine','Rotorcraft','Weight-shift-control','Powered parachute','Gyroplane','Hybrid lift','Other']"
ENGINE_TYPE="['0','1','2','3','4','5','6','7','8','9','10','11'], ['None','Reciprocating','Turbo-prop','Turbo-shaft','Turbo-jet','Turbo-fan','Ramjet','2 cycle','4 cycle','Unknown','Electric','Rotary']"
AIRWORTHINESS="['1','2','3','4','5','6','7','8','9'], ['Standard','Limited','Restricted','Experimental','Provisional','Multiple','Primary','Special flight permit','Light sport']"
REGION="['1','2','3','4','5','7','8','C','E','S'], ['Eastern','Southwestern','Central','Western-Pacific','Alaskan','Southern','European','Great Lakes','New England','Northwest Mountain']"
code() { printf "transform(%s, %s, %s)" "$1" "$2" "$1"; }

# The Mode S code is given twice, octal in MODE S CODE and hex in MODE S CODE HEX. The hex one is
# the ICAO 24-bit address ADS-B receivers report, written here the way readsb (and so the adsb
# dataset's `planes.icao`) writes it: six lower-case hex digits.
icao() { printf "lower(%s)" "${FAA_F[$1]}"; }

faa_select() {
    local path="$1" file="$2"
    faa_fields "$file"
    printf 'WITH %s AS line\nSELECT\n' "$FAA_LINE"
    case "$file" in
        MASTER) cat <<SQL
    $(f 1) AS n_number,
    concat('N', $(f 1)) AS registration,
    $(f 2) AS serial_number,
    $(f 3) AS aircraft_model_code,
    $(f 4) AS engine_model_code,
    nullIf($(n 5 UInt16), 0) AS year_manufactured,
    $(code "$(f 6)" "$REGISTRANT_TYPE") AS registrant_type,
    $(f 7) AS registrant_name,
    $(f 8) AS street,
    $(f 9) AS street2,
    $(f 10) AS city,
    $(f 11) AS state,
    $(f 12) AS zip_code,
    $(code "$(f 13)" "$REGION") AS region,
    $(f 14) AS county_code,
    $(f 15) AS country,
    $(d 16) AS last_action_date,
    $(d 17) AS certificate_issue_date,
    $(f 18) AS certification,
    $(code "substring($(f 18), 1, 1)" "$AIRWORTHINESS") AS airworthiness_class,
    $(code "$(f 19)" "$AIRCRAFT_TYPE") AS aircraft_type,
    $(code "$(f 20)" "$ENGINE_TYPE") AS engine_type,
    $(f 21) AS status_code,
    $(f 22) AS mode_s_code,
    $(f 23) = 'Y' AS fractional_owner,
    $(d 24) AS airworthiness_date,
    $(names 25 29) AS other_names,
    $(d 30) AS expiration_date,
    $(f 31) AS unique_id,
    $(f 32) AS kit_manufacturer,
    $(f 33) AS kit_model,
    $(icao 34) AS icao24
SQL
        ;;
        DEREG) cat <<SQL
    $(f 1) AS n_number,
    concat('N', $(f 1)) AS registration,
    $(f 2) AS serial_number,
    $(f 3) AS aircraft_model_code,
    $(f 4) AS status_code,
    $(f 5) AS registrant_name,
    $(f 6) AS street,
    $(f 7) AS street2,
    $(f 8) AS city,
    $(f 9) AS state,
    $(f 10) AS zip_code,
    $(f 11) AS engine_model_code,
    nullIf($(n 12 UInt16), 0) AS year_manufactured,
    $(f 13) AS certification,
    $(code "substring($(f 13), 1, 1)" "$AIRWORTHINESS") AS airworthiness_class,
    $(code "$(f 14)" "$REGION") AS region,
    $(f 15) AS county_code,
    $(f 16) AS country,
    $(d 17) AS airworthiness_date,
    $(d 18) AS cancel_date,
    $(f 19) AS mode_s_code,
    $(code "$(f 20)" "$REGISTRANT_TYPE") AS registrant_type,
    $(f 21) AS export_country,
    $(d 22) AS last_action_date,
    $(d 23) AS certificate_issue_date,
    $(f 24) AS physical_street,
    $(f 25) AS physical_street2,
    $(f 26) AS physical_city,
    $(f 27) AS physical_state,
    $(f 28) AS physical_zip_code,
    $(f 29) AS physical_county_code,
    $(f 30) AS physical_country,
    $(names 31 35) AS other_names,
    $(f 36) AS kit_manufacturer,
    $(f 37) AS kit_model,
    $(icao 38) AS icao24
SQL
        ;;
        ACFTREF) cat <<SQL
    $(f 1) AS code,
    $(f 2) AS manufacturer,
    $(f 3) AS model,
    $(code "$(f 4)" "$AIRCRAFT_TYPE") AS aircraft_type,
    $(code "$(f 5)" "$ENGINE_TYPE") AS engine_type,
    $(code "$(f 6)" "['1','2','3'], ['Land','Sea','Amphibian']") AS category,
    $(code "$(f 7)" "['0','1','2'], ['Type certificated','Not type certificated','Light sport']") AS builder_certification,
    $(n 8 UInt8) AS engines,
    $(n 9 UInt16) AS seats,
    $(f 10) AS weight_class,
    nullIf($(n 11 UInt16), 0) AS cruising_speed_mph,
    $(f 12) AS tc_data_sheet,
    $(f 13) AS tc_data_holder
SQL
        ;;
        ENGINE) cat <<SQL
    $(f 1) AS code,
    $(f 2) AS manufacturer,
    $(f 3) AS model,
    $(code "$(f 4)" "$ENGINE_TYPE") AS engine_type,
    nullIf($(n 5 UInt32), 0) AS horsepower,
    nullIf($(n 6 UInt32), 0) AS thrust_lbf
SQL
        ;;
        DEALER) cat <<SQL
    $(f 1) AS certificate_number,
    $(code "$(f 2)" "$REGISTRANT_TYPE") AS ownership,
    $(d 3) AS certificate_date,
    $(d 4) AS expiration_date,
    $(f 5) = '*' AS expired,
    $(n 6 UInt16) AS issue_count,
    $(f 7) AS name,
    $(f 8) AS street,
    $(f 9) AS street2,
    $(f 10) AS city,
    $(f 11) AS state,
    $(f 12) AS zip_code,
    $(names 14 38) AS other_names
SQL
        ;;
        DOCINDEX) cat <<SQL
    $(code "$(f 1)" "['1','2','3','4','5','9'], ['Aircraft','Engine','Propeller','Spare parts','Document','Unidentified']") AS collateral_type,
    $(f 2) AS collateral,
    $(f 3) AS party,
    $(f 4) AS document_id,
    $(d 5) AS received_date,
    $(d 6) AS processing_date,
    $(d 7) AS correction_date,
    $(f 8) AS correction,
    $(f 9) AS serial_id,
    $(f 10) AS document_type
SQL
        ;;
        RESERVED) cat <<SQL
    $(f 1) AS n_number,
    concat('N', $(f 1)) AS registration,
    $(f 2) AS registrant,
    $(f 3) AS street,
    $(f 4) AS street2,
    $(f 5) AS city,
    $(f 6) AS state,
    $(f 7) AS zip_code,
    $(d 8) AS reserved_date,
    $(f 9) AS reservation_type,
    $(d 10) AS expiration_notice_date,
    $(f 11) AS change_to_n_number,
    $(d 12) AS purge_date
SQL
        ;;
        *) die "faa_select: unknown file $file" ;;
    esac
    cat <<SQL
FROM file('$path', TSVRaw, 'raw String')
WHERE lengthUTF8(line) = $(faa_layout "$file" | cut -f2)
  AND arrayAll(p -> substringUTF8(line, p, 1) = ',', $(faa_layout "$file" | cut -f1))
SETTINGS input_format_tsv_skip_first_lines = 1, input_format_tsv_crlf_end_of_line = 1
SQL
}

# faa_fetch <dest> - downloads the zip. Dies, saying why, when the registry refuses: its CDN
# (Akamai) answers 403 to some networks outright, and a 403 never turns into data on a retry.
faa_fetch() {
    local dest="$1" code
    mkdir -p "$(dirname "$dest")"
    rm -f "$dest.part"
    code="$(curl -sS -A "$FAA_UA" --retry 5 --retry-delay 10 --max-time 1800 \
                 -o "$dest.part" -w '%{http_code}' "$FAA_ZIP_URL")" || code="${code:-000}"
    case "$code" in
        200) mv -f "$dest.part" "$dest" ;;
        403) rm -f "$dest.part"
             die "$FAA_ZIP_URL answered 403: the FAA's CDN refuses this host. Set FAA_ZIP_URL to a copy that can be reached." ;;
        *)   rm -f "$dest.part"; die "$FAA_ZIP_URL answered HTTP $code" ;;
    esac
    # An HTML error page with a 200 is not a zip.
    unzip -tq "$dest" >/dev/null 2>&1 || die "$FAA_ZIP_URL did not return a valid zip"
}

# faa_file_date <zip> - the modification date of MASTER.txt inside the zip, YYYY-MM-DD: the day
# the registry generated it, and how a build knows whether there is anything new.
faa_file_date() {
    zipinfo -T "$1" MASTER.txt 2>/dev/null | awk '{print $(NF-1)}' | head -1 \
        | sed -E 's/^([0-9]{4})([0-9]{2})([0-9]{2}).*/\1-\2-\3/'
}

# faa_run [force]
faa_run() {
    local force="${1:-0}" zip src x file table len hdr got lines bad sample check
    local now date last staged rows staging
    src="$WORK_DIR/src"
    mkdir -p "$src"
    zip="$src/ReleasableAircraft.zip"
    faa_fetch "$zip"
    date="$(faa_file_date "$zip")"
    [[ "$date" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || die "could not read the date of MASTER.txt in the zip ($date)"
    log "registry files of $date ($(stat -c %s "$zip") bytes)"
    last="$(ch_query "SELECT max(file_date) FROM \`$DB\`.faa_registry_builds")"
    if [ "$force" != 1 ] && [ "$last" = "$date" ]; then
        log "already loaded the files of $date"
        return 0
    fi

    x="$src/x"
    rm -rf "$x"; mkdir -p "$x"
    unzip -q -o "$zip" -d "$x" || die "could not unpack the zip"
    now="$(date -u '+%F %T')"
    : > "$WORK_DIR/ledger.tsv"
    : > "$WORK_DIR/checked.tsv"

    # Every file is checked before any table is touched.
    while read -r file table len; do
        [ -s "$x/$file.txt" ] || die "$file.txt is missing from the zip"
        hdr="$(head -n 1 "$x/$file.txt" | sed $'s/^\xEF\xBB\xBF//' | tr -d '\r')"
        [ "$hdr" = "$(faa_header "$file")" ] || die "$file.txt: the header changed: $hdr"
        check="$(ch_local --query "$(faa_check_select "$x/$file.txt" "$file")" --output-format TSV)" \
            || die "$file.txt: the layout check failed to run"
        IFS=$'\t' read -r lines bad sample <<<"$check"
        [ "${lines:-0}" -gt 0 ] || die "$file.txt has no records"
        [ "$bad" -le "$FAA_MAX_BAD_LINES" ] \
            || die "$file.txt: $bad of $lines lines are not $len-character records with commas where ardata.pdf puts them (lines $sample); the layout has changed"
        [ "$bad" = 0 ] || warn "$file.txt: skipping $bad malformed line(s): $sample"
        log "$file.txt: $lines records, $bad skipped"
        printf '%s\t%s\t%s\t%s\n' "$file" "$table" "$lines" "$bad" >> "$WORK_DIR/checked.tsv"
    done <<<"$FAA_FILES"

    # Then every table is built in its own staging table, and only once all seven are staged and
    # counted are they swapped in - so a failure part-way leaves yesterday's register in place,
    # not a mixture of two days.
    while IFS=$'\t' read -r file table lines bad; do
        staging="$(create_staging "$table")"
        ch_insert_local "$staging" "$(faa_select "$x/$file.txt" "$file")"
        rows="$(ch_query "SELECT count() FROM \`$DB\`.\`$staging\`")"
        [ "$rows" = "$((lines - bad))" ] || die "$table: staged $rows rows from $lines records with $bad skipped"
        printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$now" "$date" "$file" "$table" "$lines" "$bad" "$rows" >> "$WORK_DIR/ledger.tsv"
    done < "$WORK_DIR/checked.tsv"
    rm -f "$WORK_DIR/checked.tsv"

    while IFS=$'\t' read -r _ _ file table _; do
        replace_from_staging "$table" "${table}_staging"
    done < "$WORK_DIR/ledger.tsv"

    # Written after the swaps. A crash between the two costs a repeated build, never a double
    # count: every build replaces, none appends.
    ch --query "INSERT INTO \`$DB\`.faa_registry_builds (loaded_at, file_date, file, \`table\`, records, skipped, rows) FORMAT TabSeparated" \
        < "$WORK_DIR/ledger.tsv"
    rm -rf "$x"
    log "loaded the register of $date: $(awk -F'\t' '{printf "%s %s; ", $4, $7}' "$WORK_DIR/ledger.tsv")"
}
