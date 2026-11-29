# NPPES - the National Plan and Provider Enumeration System: every NPI ever issued.
#
# https://download.cms.gov/nppes/NPI_Files.html - public domain (US government work, published
# under the NPPES Data Dissemination Notice, CMS-6060-N, 72 FR 30011).
#
# CMS publishes two kinds of file, each a zip of four CSVs (the 330-column provider file and three
# reference files: other organisation names, secondary practice locations, endpoints):
#
#   NPPES_Data_Dissemination_<Month>_<Year>_V2.zip           monthly, the whole registry (1.1 GB
#                                                            zipped, 12 GB of CSV, 9.9 M NPIs)
#   NPPES_Data_Dissemination_<MMDDYY>_<MMDDYY>_Weekly_V2.zip weekly, the NPIs that changed in
#                                                            that week, whole records (6 MB)
#
# A build is the newest monthly file with every weekly file published after it applied on top:
# an NPI that appears in a weekly file takes its record from the newest weekly file that lists
# it, and from the monthly file otherwise; the reference tables likewise, kind by kind (see
# nppes_winners for why per kind). The
# whole table is rebuilt in staging and swapped, which costs a minute of reading (clickhouse-local
# reads the 12 GB provider file straight out of the zip in about 30 seconds) and cannot double
# anything.
#
# Deactivated NPIs are in the provider file too - 360,000 of them with nothing but the NPI and the
# deactivation date, plus some 19,000 deactivated-and-reactivated ones with full records - and the
# weekly files carry the week's deactivations the same way. So the separate monthly "Deactivated
# NPI Report" (an XLSX of NPI and date) adds nothing and is not read.
#
# V2 only: CMS stopped publishing the V1 layout (shorter name fields) on 2026-03-03.
#
# The 330 columns are mostly repeating groups - fifteen taxonomy slots of four fields and fifty
# "other identifier" slots of four - so the table keeps the scalar columns as columns and turns
# each group into parallel arrays of its filled slots, which is 72 columns instead of 330.
# Every column is read as a String by position, after the header of every file has been checked
# against the expected names; CMS's header is the documentation.

NPPES_BASE="${NPPES_BASE:-https://download.cms.gov/nppes}"
NPPES_INDEX="${NPPES_INDEX:-$NPPES_BASE/NPI_Files.html}"
NPPES_UA="${NPPES_UA:-ClickHouse public datasets (datasets@clickhouse.com)}"
# Wide rows: keep the blocks the server buffers small, and one insert thread (the writer's memory
# is shared with every other load).
NPPES_INSERT_ARGS=(--min_insert_block_size_rows 500000 --min_insert_block_size_bytes 268435456 --max_insert_threads 1)

# ch_insert_local reads CH_INSERT_ARGS, and it has to be set as an array statement: bash cannot pass
# an array as a per-command prefix (`CH_INSERT_ARGS=(...) cmd`), which arrives as the literal string
# "(--min_insert...)" and failed the first writer run on 2026-11-29 with a ClickHouse syntax error.
# Every insert in this dataset wants the same settings.
CH_INSERT_ARGS=("${NPPES_INSERT_ARGS[@]}")

# The four files of a bundle: <kind> <columns> <table>
NPPES_KINDS="npidata 330 nppes_providers
othername 4 nppes_other_names
pl 10 nppes_practice_locations
endpoint 19 nppes_endpoints"

# nppes_listing - the V2 zips the download page links to, one per line, monthly first. Dies if
# there is no monthly file: an empty or changed page must not read as "nothing to do".
nppes_listing() {
    local page monthly weekly
    page="$(curl -fsS -A "$NPPES_UA" --retry 5 --max-time 120 "$NPPES_INDEX")" \
        || die "could not read $NPPES_INDEX"
    monthly="$(grep -oE 'NPPES_Data_Dissemination_[A-Z][a-z]+_[0-9]{4}_V2\.zip' <<<"$page" | sort -u)"
    weekly="$(grep -oE 'NPPES_Data_Dissemination_[0-9]{6}_[0-9]{6}_Weekly_V2\.zip' <<<"$page" | sort -u)"
    [ "$(grep -c . <<<"$monthly")" = 1 ] || die "expected one monthly V2 file on $NPPES_INDEX, found: $(tr '\n' ' ' <<<"$monthly")"
    printf '%s\n' "$monthly"
    [ -z "$weekly" ] || printf '%s\n' "$weekly"
}

# nppes_fetch <name> <dir> - downloads a zip unless it is already there and intact.
nppes_fetch() {
    local name="$1" dir="$2" code
    if [ -s "$dir/$name" ] && unzip -tq "$dir/$name" >/dev/null 2>&1; then return 0; fi
    rm -f "$dir/$name.part"
    log "fetching $name"
    code="$(curl -sS -A "$NPPES_UA" --retry 5 --retry-delay 10 --max-time 7200 \
                 -o "$dir/$name.part" -w '%{http_code}' "$NPPES_BASE/$name")" || code="${code:-000}"
    [ "$code" = 200 ] || { rm -f "$dir/$name.part"; die "$NPPES_BASE/$name answered HTTP $code"; }
    unzip -tq "$dir/$name.part" >/dev/null 2>&1 || { rm -f "$dir/$name.part"; die "$name is not a valid zip"; }
    mv -f "$dir/$name.part" "$dir/$name"
}

# nppes_member <zip> <kind> - the name of a bundle's data file of that kind, e.g.
# npidata_pfile_20050523-20261102.csv (not the _fileheader.csv beside it).
nppes_member() {
    local m
    m="$(unzip -Z1 "$1" | grep -E "^$2_pfile_[0-9]{8}-[0-9]{8}\.csv\$")" || true
    [ "$(grep -c . <<<"$m")" = 1 ] || die "$(basename "$1"): expected one $2 file, found: $(tr '\n' ' ' <<<"$m")"
    printf '%s' "$m"
}

# nppes_period_end <member> - the last day the file covers, YYYYMMDD (its name ends -YYYYMMDD.csv).
nppes_period_end() { sed -E 's/.*-([0-9]{8})\.csv$/\1/' <<<"$1"; }

# nppes_check_header <zip> <kind> <columns> - the data file's own first line, against what the
# header file beside it says and against the column count we read by position.
nppes_check_header() {
    local zip="$1" kind="$2" n="$3" member hdr got
    member="$(nppes_member "$zip" "$kind")"
    hdr="${member%.csv}_fileheader.csv"
    got="$(unzip -p "$zip" "$hdr" | tr -d '\r')"
    [ "$(tr ',' '\n' <<<"$got" | grep -c .)" = "$n" ] || die "$(basename "$zip") $hdr: expected $n columns: $got"
    [ "$got" = "$(nppes_expected_header "$kind")" ] || die "$(basename "$zip") $hdr: the header changed: $got"
}

nppes_expected_header() {
    case "$1" in
        npidata)
            local h='"NPI","Entity Type Code","Replacement NPI","Employer Identification Number (EIN)","Provider Organization Name (Legal Business Name)","Provider Last Name (Legal Name)","Provider First Name","Provider Middle Name","Provider Name Prefix Text","Provider Name Suffix Text","Provider Credential Text","Provider Other Organization Name","Provider Other Organization Name Type Code","Provider Other Last Name","Provider Other First Name","Provider Other Middle Name","Provider Other Name Prefix Text","Provider Other Name Suffix Text","Provider Other Credential Text","Provider Other Last Name Type Code","Provider First Line Business Mailing Address","Provider Second Line Business Mailing Address","Provider Business Mailing Address City Name","Provider Business Mailing Address State Name","Provider Business Mailing Address Postal Code","Provider Business Mailing Address Country Code (If outside U.S.)","Provider Business Mailing Address Telephone Number","Provider Business Mailing Address Fax Number","Provider First Line Business Practice Location Address","Provider Second Line Business Practice Location Address","Provider Business Practice Location Address City Name","Provider Business Practice Location Address State Name","Provider Business Practice Location Address Postal Code","Provider Business Practice Location Address Country Code (If outside U.S.)","Provider Business Practice Location Address Telephone Number","Provider Business Practice Location Address Fax Number","Provider Enumeration Date","Last Update Date","NPI Deactivation Reason Code","NPI Deactivation Date","NPI Reactivation Date","Provider Sex Code","Authorized Official Last Name","Authorized Official First Name","Authorized Official Middle Name","Authorized Official Title or Position","Authorized Official Telephone Number"' i
            for i in $(seq 1 15); do
                h+=",\"Healthcare Provider Taxonomy Code_$i\",\"Provider License Number_$i\",\"Provider License Number State Code_$i\",\"Healthcare Provider Primary Taxonomy Switch_$i\""
            done
            for i in $(seq 1 50); do
                h+=",\"Other Provider Identifier_$i\",\"Other Provider Identifier Type Code_$i\",\"Other Provider Identifier State_$i\",\"Other Provider Identifier Issuer_$i\""
            done
            h+=',"Is Sole Proprietor","Is Organization Subpart","Parent Organization LBN","Parent Organization TIN","Authorized Official Name Prefix Text","Authorized Official Name Suffix Text","Authorized Official Credential Text"'
            for i in $(seq 1 15); do h+=",\"Healthcare Provider Taxonomy Group_$i\""; done
            h+=',"Certification Date"'
            printf '%s' "$h" ;;
        othername) printf '%s' '"NPI","Provider Other Organization Name","Provider Other Organization Name Type Code","Created Date"' ;;
        pl) printf '%s' '"NPI","Provider Secondary Practice Location Address- Address Line 1","Provider Secondary Practice Location Address-  Address Line 2","Provider Secondary Practice Location Address - City Name","Provider Secondary Practice Location Address - State Name","Provider Secondary Practice Location Address - Postal Code","Provider Secondary Practice Location Address - Country Code (If outside U.S.)","Provider Secondary Practice Location Address - Telephone Number","Provider Secondary Practice Location Address - Telephone Extension","Provider Practice Location Address - Fax Number"' ;;
        endpoint) printf '%s' '"NPI","Endpoint Type","Endpoint Type Description","Endpoint","Affiliation","Endpoint Description","Affiliation Legal Business Name","Use Code","Use Description","Other Use Description","Content Type","Content Description","Other Content Description","Affiliation Address Line One","Affiliation Address Line Two","Affiliation Address City","Affiliation Address State","Affiliation Address Country","Affiliation Address Postal Code"' ;;
        *) die "nppes_expected_header: unknown kind $1" ;;
    esac
}

# The structure of a file read by position: c1 String, ..., c<n> String.
nppes_structure() { seq 1 "$1" | sed 's/.*/c& String/' | paste -sd, -; }

# MM/DD/YYYY; blank is NULL. Every date in NPPES is 2005-05-23 or later.
d() { printf "toDate(parseDateTimeInJodaSyntaxOrNull(c%s, 'MM/dd/yyyy'))" "$1"; }
# A slot group as an array of the filled slots: slot i of a group of width w starting at column s
# is column s + (i - 1) * w + offset.
slots() {
    local start="$1" width="$2" count="$3" offset="$4" i a=()
    for ((i = 0; i < count; i++)); do a+=("c$((start + i * width + offset))"); done
    local IFS=,
    printf '[%s]' "${a[*]}"
}

# nppes_source <files> <kind> - a UNION ALL over the given "<zip>\t<rank>" lines, reading that
# kind's file out of each zip, with the rank (0 for the monthly file, higher is newer) as `_rank`
# and the file name as `_file`.
nppes_source() {
    local list="$1" kind="$2" n zip rank member parts=()
    n="$(awk -v k="$kind" '$1 == k {print $2}' <<<"$NPPES_KINDS")"
    while IFS=$'\t' read -r zip rank; do
        member="$(nppes_member "$zip" "$kind")"
        parts+=("SELECT *, toUInt16($rank) AS _rank, '$member' AS _file FROM file('$zip :: $member', CSV, '$(nppes_structure "$n")')")
    done <<<"$list"
    local IFS=$'\n'
    printf '%s\n' "${parts[0]}"
    local i
    for ((i = 1; i < ${#parts[@]}; i++)); do printf 'UNION ALL %s\n' "${parts[$i]}"; done
}

# nppes_winners <files> <kind> - for every NPI that a weekly file has rows of this kind for, the
# newest such file: a CTE of (npi, winning rank) that the survivors below are filtered by.
#
# Per kind, not from the provider file, because a weekly file's reference rows are a complete
# set for the NPIs it carries them for, but it does not carry them for every NPI it updates.
# Measured on the first weekly file after the November 2026 monthly one: of the 4,039 updated
# NPIs that had secondary practice locations, 3,413 came with a full set again (2,147 identical,
# 834 with more, 146 with fewer - so removals do arrive this way) and 626 came with none. Reading
# "none" as "all removed" would drop real locations; reading it as "unchanged" leaves a removal
# stale until the next monthly file, which corrects it. This takes the second.
nppes_winners() {
    local weekly
    # Only the weekly files: the monthly one is rank 0 and could never win.
    weekly="$(awk -F'\t' '$2 > 0' <<<"$1")"
    if [ -z "$weekly" ]; then
        echo "winners AS (SELECT '' AS w_npi, toUInt16(0) AS w_rank WHERE 0)"
        return
    fi
    cat <<SQL
winners AS
(
    SELECT c1 AS w_npi, max(_rank) AS w_rank
    FROM ($(nppes_source "$weekly" "$2" | sed 's/SELECT \*,/SELECT c1,/'))
    GROUP BY c1
)
SQL
}

# The rows of one kind that survive: the monthly file's rows for NPIs no weekly file has rows of
# this kind for, plus each such NPI's rows from the newest weekly file that has them.
nppes_survivors() {
    local list="$1" kind="$2"
    cat <<SQL
WITH $(nppes_winners "$list" "$kind")
SELECT * FROM ($(nppes_source "$list" "$kind")) AS s
WHERE (s._rank = 0 AND s.c1 NOT IN (SELECT w_npi FROM winners))
   OR (s._rank > 0 AND (s.c1, s._rank) IN (SELECT w_npi, w_rank FROM winners))
SQL
}

nppes_select() {
    local list="$1" kind="$2"
    case "$kind" in
        npidata) cat <<SQL
SELECT
    toUInt64(c1) AS npi,
    transform(c2, ['1', '2'], ['Individual', 'Organization'], c2) AS entity_type,
    toUInt64OrNull(c3) AS replacement_npi,
    c4 AS ein,
    c5 AS organization_name,
    c6 AS last_name,
    c7 AS first_name,
    c8 AS middle_name,
    c9 AS name_prefix,
    c10 AS name_suffix,
    c11 AS credential,
    c12 AS other_organization_name,
    transform(c13, ['1','2','3','4','5','6'], ['Former name','Professional name','Doing business as','Former legal business name','Other name','Other names in nppes_other_names'], c13) AS other_organization_name_type,
    c14 AS other_last_name,
    c15 AS other_first_name,
    c16 AS other_middle_name,
    c17 AS other_name_prefix,
    c18 AS other_name_suffix,
    c19 AS other_credential,
    transform(c20, ['1','2','3','4','5'], ['Former name','Professional name','Doing business as','Former legal business name','Other name'], c20) AS other_last_name_type,
    c21 AS mailing_address_1,
    c22 AS mailing_address_2,
    c23 AS mailing_city,
    c24 AS mailing_state,
    c25 AS mailing_postal_code,
    c26 AS mailing_country,
    c27 AS mailing_phone,
    c28 AS mailing_fax,
    c29 AS practice_address_1,
    c30 AS practice_address_2,
    c31 AS practice_city,
    c32 AS practice_state,
    c33 AS practice_postal_code,
    c34 AS practice_country,
    c35 AS practice_phone,
    c36 AS practice_fax,
    $(d 37) AS enumeration_date,
    $(d 38) AS last_update_date,
    $(d 40) AS deactivation_date,
    $(d 41) AS reactivation_date,
    c42 AS sex,
    c43 AS authorized_official_last_name,
    c44 AS authorized_official_first_name,
    c45 AS authorized_official_middle_name,
    c46 AS authorized_official_title,
    c47 AS authorized_official_phone,
    c312 AS authorized_official_name_prefix,
    c313 AS authorized_official_name_suffix,
    c314 AS authorized_official_credential,
    arrayMap(i -> tx_code[i], tx) AS taxonomy_codes,
    arrayMap(i -> tx_license[i], tx) AS taxonomy_licenses,
    arrayMap(i -> tx_state[i], tx) AS taxonomy_license_states,
    arrayMap(i -> tx_primary[i], tx) AS taxonomy_primary,
    arrayMap(i -> tx_group[i], tx) AS taxonomy_groups,
    -- One taxonomy is primary (switch Y). A provider with a single taxonomy and no switch set has
    -- that one; a provider with several and none marked has none.
    if(has(taxonomy_primary, 'Y'), taxonomy_codes[indexOf(taxonomy_primary, 'Y')],
       if(length(taxonomy_codes) = 1, taxonomy_codes[1], '')) AS primary_taxonomy,
    arrayMap(i -> oi_id[i], oi) AS other_ids,
    arrayMap(i -> oi_type[i], oi) AS other_id_types,
    arrayMap(i -> oi_state[i], oi) AS other_id_states,
    arrayMap(i -> oi_issuer[i], oi) AS other_id_issuers,
    c308 AS is_sole_proprietor,
    c309 AS is_organization_subpart,
    c310 AS parent_organization_name,
    c311 AS parent_organization_tin,
    $(d 330) AS certification_date,
    _file AS source_file
FROM
(
    SELECT *,
        $(slots 48 4 15 0) AS tx_code, $(slots 48 4 15 1) AS tx_license,
        $(slots 48 4 15 2) AS tx_state, $(slots 48 4 15 3) AS tx_primary,
        $(slots 315 1 15 0) AS tx_group,
        $(slots 108 4 50 0) AS oi_id, $(slots 108 4 50 1) AS oi_type,
        $(slots 108 4 50 2) AS oi_state, $(slots 108 4 50 3) AS oi_issuer,
        -- The filled slots. The slots are not always contiguous, so they are picked by index.
        arrayFilter(i -> tx_code[i] != '', range(1, 16)) AS tx,
        arrayFilter(i -> oi_id[i] != '' OR oi_type[i] != '', range(1, 51)) AS oi
    FROM ($(nppes_survivors "$list" npidata))
)
SETTINGS input_format_csv_skip_first_lines = 1
SQL
        ;;
        othername) cat <<SQL
SELECT
    toUInt64(c1) AS npi,
    c2 AS other_organization_name,
    transform(c3, ['3','4','5'], ['Doing business as','Former legal business name','Other name'], c3) AS name_type,
    $(d 4) AS created_date,
    _file AS source_file
FROM ($(nppes_survivors "$list" othername))
SETTINGS input_format_csv_skip_first_lines = 1
SQL
        ;;
        pl) cat <<SQL
SELECT
    toUInt64(c1) AS npi,
    c2 AS address_1,
    c3 AS address_2,
    c4 AS city,
    c5 AS state,
    c6 AS postal_code,
    c7 AS country,
    c8 AS phone,
    c9 AS phone_extension,
    c10 AS fax,
    _file AS source_file
FROM ($(nppes_survivors "$list" pl))
SETTINGS input_format_csv_skip_first_lines = 1
SQL
        ;;
        endpoint) cat <<SQL
SELECT
    toUInt64(c1) AS npi,
    c2 AS endpoint_type,
    c3 AS endpoint_type_description,
    c4 AS endpoint,
    c5 = 'Y' AS affiliation,
    c6 AS endpoint_description,
    c7 AS affiliation_legal_business_name,
    c8 AS use_code,
    c9 AS use_description,
    c10 AS other_use_description,
    c11 AS content_type,
    c12 AS content_description,
    c13 AS other_content_description,
    c14 AS affiliation_address_1,
    c15 AS affiliation_address_2,
    c16 AS affiliation_city,
    c17 AS affiliation_state,
    c18 AS affiliation_country,
    c19 AS affiliation_postal_code,
    _file AS source_file
FROM ($(nppes_survivors "$list" endpoint))
SETTINGS input_format_csv_skip_first_lines = 1
SQL
        ;;
        *) die "nppes_select: unknown kind $kind" ;;
    esac
}

# nppes_count_select <list> <kind> - rows per file of one kind, straight from the CSVs: the
# source's own count, which goes into the ledger beside what was loaded.
nppes_count_select() {
    cat <<SQL
SELECT _file, count() FROM ($(nppes_source "$1" "$2" | sed 's/SELECT \*,/SELECT c1,/')) GROUP BY _file ORDER BY _file
SETTINGS input_format_csv_skip_first_lines = 1
SQL
}

# nppes_run [force]
nppes_run() {
    local force="${1:-0}" src listing monthly name member mend wend rank list="" built kind n table
    local staging rows now expected
    src="$WORK_DIR/src"
    mkdir -p "$src"
    listing="$(nppes_listing)" || die "could not list the NPPES files"
    monthly="$(head -n 1 <<<"$listing")"
    nppes_fetch "$monthly" "$src"
    member="$(nppes_member "$src/$monthly" npidata)"
    mend="$(nppes_period_end "$member")"
    list="$src/$monthly"$'\t'"0"
    rank=0
    # Weekly files newer than the monthly one, oldest first, so that rank grows with time.
    while read -r name; do
        [ -n "$name" ] || continue
        wend="$(sed -E 's/.*_[0-9]{6}_([0-9]{2})([0-9]{2})([0-9]{2})_Weekly_V2\.zip/20\3\1\2/' <<<"$name")"
        [ "$wend" -gt "$mend" ] || continue
        printf '%s\t%s\n' "$wend" "$name"
    done < <(tail -n +2 <<<"$listing") | sort > "$WORK_DIR/weekly.tsv"
    while IFS=$'\t' read -r wend name; do
        nppes_fetch "$name" "$src"
        rank=$((rank + 1))
        list+=$'\n'"$src/$name"$'\t'"$rank"
    done < "$WORK_DIR/weekly.tsv"
    # Only the files in this build stay; last month's bundle and superseded weeklies go.
    find "$src" -maxdepth 1 -name '*.zip' | while read -r f; do
        grep -qF "$f"$'\t' <<<"$list" || rm -f "$f"
    done
    log "build: $monthly (to $mend) and $(grep -c . "$WORK_DIR/weekly.tsv" || true) weekly file(s)"

    built="$(cut -f1 <<<"$list" | xargs -n1 basename | sort | paste -sd' ' -)"
    if [ "$force" != 1 ] && [ "$(ch_query "SELECT argMax(files, loaded_at) FROM \`$DB\`.nppes_files")" = "$built" ]; then
        log "already built from these files"
        return 0
    fi

    while IFS=$'\t' read -r zip rank; do
        while read -r kind n table; do nppes_check_header "$zip" "$kind" "$n"; done <<<"$NPPES_KINDS"
    done <<<"$list"

    now="$(date -u '+%F %T')"
    : > "$WORK_DIR/ledger.tsv"
    while read -r kind n table; do
        # The source's own count per file, read independently of the transform.
        ch_local --query "$(nppes_count_select "$list" "$kind")" --output-format TSV > "$WORK_DIR/count-$kind.tsv" \
            || die "$kind: could not count the source rows"
        staging="$(create_staging "$table")"
        ch_insert_local "$staging" "$(nppes_select "$list" "$kind")" \
            || die "$table: the load failed"
        rows="$(ch_query "SELECT count() FROM \`$DB\`.\`$staging\`")"
        # Every file's surviving rows, from the staged table, beside what each file held.
        ch_query "SELECT source_file, count() FROM \`$DB\`.\`$staging\` GROUP BY source_file" > "$WORK_DIR/loaded-$kind.tsv"
        while IFS=$'\t' read -r name expected; do
            printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$now" "$built" "$table" "$name" "$expected" \
                "$(awk -F'\t' -v f="$name" '$1 == f {print $2}' "$WORK_DIR/loaded-$kind.tsv" | grep . || echo 0)" "$rows"
        done < "$WORK_DIR/count-$kind.tsv" >> "$WORK_DIR/ledger.tsv"
        log "$table: staged $(printf "%'d" "$rows") rows"
    done <<<"$NPPES_KINDS"

    # The provider table must hold exactly one row per NPI in the monthly file plus the NPIs that
    # are new in the weeklies - checked as "unique, and no fewer than the monthly file".
    [ "$(ch_query "SELECT count() = uniqExact(npi) FROM \`$DB\`.nppes_providers_staging")" = 1 ] \
        || die "nppes_providers_staging repeats an NPI"
    expected="$(awk -F'\t' '$3 == "nppes_providers" && $4 ~ /^npidata_pfile_20050523-/ {print $5}' "$WORK_DIR/ledger.tsv")"
    rows="$(ch_query "SELECT count() FROM \`$DB\`.nppes_providers_staging")"
    [ "$rows" -ge "${expected:-0}" ] && [ "$rows" -ge "${NPPES_MIN_PROVIDERS:-9000000}" ] \
        || die "only $rows providers staged against $expected in the monthly file; refusing to swap"

    while read -r kind n table; do
        replace_from_staging "$table" "${table}_staging"
    done <<<"$NPPES_KINDS"

    # After the swaps: a crash in between repeats the build, it cannot double anything.
    ch --query "INSERT INTO \`$DB\`.nppes_files (loaded_at, files, \`table\`, file, source_rows, loaded_rows, table_rows) FORMAT TabSeparated" \
        < "$WORK_DIR/ledger.tsv"
    log "built from $built"
}
