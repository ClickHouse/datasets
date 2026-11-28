# FARA - the Foreign Agents Registration Act register, from the Justice Department's bulk files.
#
# https://efile.fara.gov/ords/fara/f?p=API:BULKDATA - public domain: "Unless otherwise indicated,
# information on Department of Justice websites is in the public domain and may be copied and
# distributed without permission" (https://www.justice.gov/legalpolicies).
#
# Four zipped CSVs, each the entire data set, regenerated every day (Last-Modified about 10:15
# UTC): Registrants, ForeignPrincipals, ShortForms and RegistrantDocs. 35 MB unzipped in total, so
# every build reads all four and replaces all four tables through staging; nothing appends, and a
# build that dies part way leaves yesterday's tables in place. The API on the same host serves
# the same records, a registrant at a time, at five requests per ten seconds - there is nothing in
# it the bulk files lack, so it is not used.
#
# Three traps in the files, all handled in fara_to_tsv:
#   - They are Windows-1252, not UTF-8 (the page says ISO-8859-1, but the curly quotes are 0x91-0x97,
#     which only cp1252 defines). Decoded as cp1252, with the five bytes cp1252 leaves undefined
#     falling back to Latin-1 rather than failing the build.
#   - Quotes inside values are not escaped. Every field is quoted, but 15 foreign-principal rows
#     carry a bare `"` inside one ("Saudi Arabia Railways ("SAR") , through ...", `""Nikola
#     obrazopisov" 12 Sofia`), and a CSV parser splits those rows into 13 or 14 fields or merges two
#     into one. Since every field is quoted, the record separator is `"CRLF"` and the field separator
#     is `","`, and splitting on exactly those reads all 17,804 rows at the right width; a properly
#     doubled `""` (which the files also use) is then undoubled. Every record is checked for width.
#   - Values contain line breaks - CRLF and lone CRs inside addresses and names - which is why the
#     split is on the quoted sequence and not on lines. They are normalised to LF.
#
# Dates are MM/DD/YYYY and go back to 1942, so Date32. Read by position after the header has been
# compared, name for name, with the one this loader was written against.

FARA_BASE="${FARA_BASE:-https://efile.fara.gov/bulk/zip}"
FARA_UA="${FARA_UA:-ClickHouse public datasets (datasets@clickhouse.com)}"

# file  table  minimum rows (2026-11-28: 7,114 / 17,804 / 44,817 / 155,067; the register only grows)
fara_list() {
    cat <<'LIST'
Registrants        fara_registrants         7000
ForeignPrincipals  fara_foreign_principals  17500
ShortForms         fara_short_forms         44000
RegistrantDocs     fara_registrant_docs     150000
LIST
}

# The headers, exactly as the files spell them, joined with '|'.
fara_header() {
    case "$1" in
        Registrants)       echo 'Registration Number|Registration Date|Termination Date|Name|Business Name|Address 1|Address 2|City|State|Zip' ;;
        ForeignPrincipals) echo 'Foreign Principal Termination Date|Foreign Principal|Foreign Principal Registration Date|Country/Location Represented|Registration Number|Registrant Date|Registrant Name|Address 1|Address 2|City|State|Zip' ;;
        ShortForms)        echo 'Short Form Termination Date|Short Form Date|Short Form Last Name|Short Form First Name|Registration Number|Registration Date|Registrant Name|Address 1|Address 2|City|State|Zip' ;;
        RegistrantDocs)    echo 'Date Stamped|Registrant Name|Registration Number|Document Type|Short Form Name|Foreign Principal Name|Foreign Principal Country|URL' ;;
        *) die "unknown FARA file $1" ;;
    esac
}

# fara_to_tsv <csv> <header> <tsv> - converts, checks, prints the number of records
fara_to_tsv() {
    python3 -I - "$1" "$2" "$3" <<'PY'
import codecs, sys
src, header, dst = sys.argv[1], sys.argv[2].split("|"), sys.argv[3]
# cp1252 leaves 0x81, 0x8D, 0x8F, 0x90 and 0x9D undefined; take those as Latin-1 instead of failing.
codecs.register_error("latin1", lambda e: (e.object[e.start:e.end].decode("latin-1"), e.end))
data = open(src, "rb").read().decode("cp1252", errors="latin1")
if not (data.startswith('"') and data.endswith('"\r\n')):
    sys.exit("%s: does not start and end with a quoted field" % src)
records = data[1:-3].split('"\r\n"')
got = records[0].split('","')
if got != header:
    sys.exit("%s: header changed\n  expected: %s\n  found:    %s" % (src, header, got))
n = len(header)
esc = lambda v: (v.replace("\r\n", "\n").replace("\r", "\n").replace('""', '"')
                  .replace("\\", "\\\\").replace("\t", "\\t").replace("\n", "\\n"))
with open(dst, "w", encoding="utf-8") as out:
    for i, r in enumerate(records[1:], 1):
        f = r.split('","')
        if len(f) != n:
            sys.exit("%s: record %d has %d fields, expected %d: %r" % (src, i, len(f), n, r[:200]))
        out.write("\t".join(map(esc, f)) + "\n")
print(len(records) - 1)
PY
}

# A MM/DD/YYYY string to a Date32; NULL when empty. Anything else that is not a date fails the
# build: the format has not changed in the life of the files, and if it does the columns are
# probably not where they were either.
fara_date() {
    printf "if(trimBoth(%s) = '', NULL, toDate32OrNull(concat(substring(trimBoth(%s), 7, 4), '-', substring(trimBoth(%s), 1, 2), '-', substring(trimBoth(%s), 4, 2))) + throwIf(NOT match(trimBoth(%s), '^[0-9]{2}/[0-9]{2}/[0-9]{4}\$'), 'FARA date not MM/DD/YYYY'))" "$1" "$1" "$1" "$1" "$1"
}
fara_regnum() {
    printf "toUInt32(toUInt32(trimBoth(%s)) + throwIf(NOT match(trimBoth(%s), '^[0-9]+\$'), 'FARA registration number is not a number'))" "$1" "$1"
}

# fara_select <file> <tsv> - the SELECT for clickhouse-local, by position
fara_select() {
    local file="$1" tsv="$2" n cols
    n="$(fara_header "$file" | awk -F'|' '{print NF}')"
    cols="$(seq 1 "$n" | sed 's/.*/c& String/' | paste -sd, -)"
    case "$file" in
        Registrants) cat <<SQL
SELECT $(fara_regnum c1) AS registration_number,
       assumeNotNull($(fara_date c2)) AS registration_date,
       $(fara_date c3) AS termination_date,
       trimBoth(c4) AS name, trimBoth(c5) AS business_name,
       trimBoth(c6) AS address_1, trimBoth(c7) AS address_2, trimBoth(c8) AS city,
       trimBoth(c9) AS state, trimBoth(c10) AS zip
FROM file('$tsv', TSV, '$cols')
SQL
        ;;
        ForeignPrincipals) cat <<SQL
SELECT trimBoth(c4) AS country, $(fara_regnum c5) AS registration_number,
       trimBoth(c2) AS foreign_principal,
       assumeNotNull($(fara_date c3)) AS foreign_principal_registration_date,
       $(fara_date c1) AS foreign_principal_termination_date,
       trimBoth(c7) AS registrant_name, assumeNotNull($(fara_date c6)) AS registrant_date,
       trimBoth(c8) AS address_1, trimBoth(c9) AS address_2, trimBoth(c10) AS city,
       trimBoth(c11) AS state, trimBoth(c12) AS zip
FROM file('$tsv', TSV, '$cols')
SQL
        ;;
        ShortForms) cat <<SQL
SELECT $(fara_regnum c5) AS registration_number,
       trimBoth(c3) AS last_name, trimBoth(c4) AS first_name,
       $(fara_date c2) AS short_form_date, $(fara_date c1) AS short_form_termination_date,
       assumeNotNull($(fara_date c6)) AS registration_date, trimBoth(c7) AS registrant_name,
       trimBoth(c8) AS address_1, trimBoth(c9) AS address_2, trimBoth(c10) AS city,
       trimBoth(c11) AS state, trimBoth(c12) AS zip
FROM file('$tsv', TSV, '$cols')
SQL
        ;;
        RegistrantDocs) cat <<SQL
SELECT $(fara_regnum c3) AS registration_number, $(fara_date c1) AS date_stamped,
       trimBoth(c4) AS document_type, trimBoth(c2) AS registrant_name,
       trimBoth(c5) AS short_form_name, trimBoth(c6) AS foreign_principal_name,
       trimBoth(c7) AS foreign_principal_country, trimBoth(c8) AS url
FROM file('$tsv', TSV, '$cols')
SQL
        ;;
    esac
}

# fara_fetch <file> <dir> -> downloads and unpacks FARA_All_<file>.csv.zip into <dir>, prints
# "<last-modified epoch>". Dies on any failure: there is one unit of work, and a refusing source
# means no build today, not a partial one.
fara_fetch() {
    local file="$1" dir="$2" url zip hdr len lm members
    url="$FARA_BASE/FARA_All_$file.csv.zip"
    zip="$dir/FARA_All_$file.csv.zip"
    hdr="$dir/$file.headers"
    curl -fsS --retry 5 --retry-delay 10 --max-time 900 -A "$FARA_UA" -D "$hdr" -o "$zip" "$url" \
        || die "$file: download of $url failed"
    len="$(tr -d '\r' < "$hdr" | sed -n -E 's/^[Cc]ontent-[Ll]ength: *([0-9]+)$/\1/p' | tail -1)"
    lm="$(tr -d '\r' < "$hdr" | sed -n -E 's/^[Ll]ast-[Mm]odified: *(.*)$/\1/p' | tail -1)"
    [ -n "$len" ] && [ "$len" = "$(stat -c %s "$zip")" ] \
        || die "$file: got $(stat -c %s "$zip") bytes, the server announced ${len:-nothing}"
    [ -n "$lm" ] || die "$file: no Last-Modified"
    members="$(unzip -Z1 "$zip")" || die "$file: not a zip"
    [ "$members" = "FARA_All_$file.csv" ] || die "$file: unexpected zip contents: $(tr '\n' ' ' <<<"$members")"
    rm -f "$dir/FARA_All_$file.csv"
    unzip -q -o "$zip" -d "$dir" || die "$file: could not unpack"
    rm -f "$zip"
    date -u -d "$lm" +%s
}

# fara_run [force] - fetch all four, rebuild all four tables if any file changed, record the build
fara_run() {
    local force="${1:-0}" src file table min lm last tsv records changed=0 now stage qid rows
    src="$WORK_DIR/src"
    rm -rf "$src"; mkdir -p "$src"
    : > "$WORK_DIR/files.tsv"
    while read -r file table min; do
        [ -n "$file" ] || continue
        lm="$(fara_fetch "$file" "$src")"
        last="$(ch_query "SELECT toUnixTimestamp(max(last_modified)) FROM \`$DB\`.fara_files
                          WHERE file = '$file' AND loaded_at = (SELECT max(loaded_at) FROM \`$DB\`.fara_files)")"
        [ "$lm" = "${last:-0}" ] || changed=1
        tsv="$src/$file.tsv"
        records="$(fara_to_tsv "$src/FARA_All_$file.csv" "$(fara_header "$file")" "$tsv")" \
            || die "$file: could not convert the CSV"
        [ "$records" -ge "$min" ] || die "$file: only $records records; refusing to replace $table"
        printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$file" "$table" "$lm" "$(stat -c %s "$src/FARA_All_$file.csv")" "$records" "$min" \
            >> "$WORK_DIR/files.tsv"
        log "$file: $(printf "%'d" "$records") records, Last-Modified $(date -u -d "@$lm" '+%F %T')"
    done < <(fara_list)

    if [ "$changed" = 0 ] && [ "$force" != 1 ]; then
        log "no file has changed since the last build"
        return 0
    fi

    # All four staged and checked before any is swapped in, so a failure leaves every table as it
    # was rather than three new and one old.
    now="$(date -u +%s)"
    : > "$WORK_DIR/ledger.tsv"
    while IFS=$'\t' read -r file table lm bytes records min; do
        stage="$(create_staging "$table")"
        qid="fara-$file-$now"
        INSERT_QUERY_ID="$qid" ch_insert_local "$stage" "$(fara_select "$file" "$src/$file.tsv")" \
            || die "$file: the insert failed"
        rows="$(inserted_rows "$qid")"
        [ "$rows" = "$records" ] || die "$file: parsed $records records but the insert wrote $rows rows"
        [ "$(ch_query "SELECT count() FROM \`$DB\`.\`$stage\`")" = "$records" ] \
            || die "$file: $stage does not hold the $records rows that were inserted"
        printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$file" "$(date -u -d "@$lm" '+%F %T')" "$bytes" "$records" "$rows" \
            "$(date -u -d "@$now" '+%F %T')" >> "$WORK_DIR/ledger.tsv"
    done < "$WORK_DIR/files.tsv"
    while IFS=$'\t' read -r file table lm bytes records min; do
        replace_from_staging "$table" "${table}_staging"
    done < "$WORK_DIR/files.tsv"
    ch --query "INSERT INTO \`$DB\`.fara_files (file, last_modified, bytes, records, rows, loaded_at) FORMAT TabSeparated" \
        < "$WORK_DIR/ledger.tsv"
    rm -rf "$src"
    log "rebuilt: $(cut -f1,5 "$WORK_DIR/ledger.tsv" | tr '\t\n' '= ')"
}
