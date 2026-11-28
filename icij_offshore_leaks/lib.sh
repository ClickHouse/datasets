# ICIJ Offshore Leaks Database - the companies, people, intermediaries and addresses of the
# Offshore Leaks, Bahamas Leaks, Panama Papers, Paradise Papers and Pandora Papers.
#
# https://offshoreleaks.icij.org/pages/database - "The ICIJ Offshore Leaks Database is licensed
# under the Open Database License and its contents under Creative Commons Attribution-ShareAlike
# license. Always cite the International Consortium of Investigative Journalists when using this
# data." ODbL 1.0 and CC BY-SA 3.0; both texts are in icij_offshore_leaks/LICENSE-icij.txt.
#
# The download is one zip, 73 MB, of the Neo4j graph exported as six CSVs - five node files and
# one relationship file - plus an empty GENERATED_ON_<yyyymmdd>.txt that dates the export. ICIJ
# regenerates it now and then (Last-Modified 2026-11-26 on the copy this was written against);
# the leaks themselves are closed, the newest data being the Pandora Papers of 2021.
#
# The whole thing is two million nodes and three million edges, read in seconds, so every build
# is a full rebuild through staging tables, swapped in when the zip changes.
#
# Traps, each handled here:
#   - A node can be in two files. 1,139 node ids appear both as an officer and as an intermediary
#     (a law firm that is also a shareholder, say) - the graph gives a node several labels and
#     the export writes it once per label. The table keeps both rows; its key is
#     (node_id, node_type).
#   - Values span lines: nodes-entities.csv is 814,617 lines and 814,344 records. The files are
#     read as CSV, never line by line, and the row counts the ledger keeps are records.
#   - Dates are `23-MAR-2006`, back to the 18th century, so Date32 and not Date (which would turn
#     16,705 pre-1970 entity dates into 1970-01-01). Relationship dates also come as
#     `1995-06-10`, `1996`, `OCT-2019`, `*` and `07/04/2005` (12,361 of those, with nothing to say
#     whether the month or the day comes first); the parsed column takes `23-MAR-2006` and
#     `1995-06-10`, leaves the rest NULL, and the text is kept verbatim beside it. A few dates are
#     plain typos (year 199, 2812, 5015) and are kept as given.
#   - Countries are lists, `VGB;IDN` / `British Virgin Islands;Indonesia`, made arrays here.
#   - Each file has its own columns, in an order that is not documented. They are read by
#     position after checking each header against the one this loader expects, exactly.

ICIJ_URL="${ICIJ_URL:-https://offshoreleaks-data.icij.org/offshoreleaks/csv/full-oldb.LATEST.zip}"
ICIJ_UA="${ICIJ_UA:-ClickHouse public datasets (datasets@clickhouse.com)}"

# file -> expected header, verbatim
declare -A ICIJ_HEADERS=(
    [nodes-entities.csv]='node_id,name,original_name,former_name,jurisdiction,jurisdiction_description,company_type,address,internal_id,incorporation_date,inactivation_date,struck_off_date,dorm_date,status,service_provider,ibcRUC,country_codes,countries,sourceID,valid_until,note'
    [nodes-officers.csv]='node_id,name,countries,country_codes,sourceID,valid_until,note'
    [nodes-intermediaries.csv]='node_id,name,status,internal_id,address,countries,country_codes,sourceID,valid_until,note'
    [nodes-addresses.csv]='node_id,address,name,countries,country_codes,sourceID,valid_until,note'
    [nodes-others.csv]='node_id,name,type,incorporation_date,struck_off_date,closed_date,jurisdiction,jurisdiction_description,countries,country_codes,sourceID,valid_until,note'
    [relationships.csv]='node_id_start,node_id_end,rel_type,link,status,start_date,end_date,sourceID'
)

# icij_head -> "<last-modified epoch>\t<etag>\t<bytes>" of the zip, or fails
icij_head() {
    curl -fsSI --retry 5 --max-time 120 -A "$ICIJ_UA" "$ICIJ_URL" | tr -d '\r' | python3 -I -c '
import sys, email.utils
h = {}
for line in sys.stdin:
    k, _, v = line.partition(":")
    h[k.strip().lower()] = v.strip()
lm = h.get("last-modified"); n = h.get("content-length")
if not lm or not n:
    sys.exit("no Last-Modified or Content-Length")
print("%d\t%s\t%s" % (email.utils.parsedate_to_datetime(lm).timestamp(), h.get("etag", "").strip("\""), n))
'
}

# icij_check_zip <zip> - check every expected file is in the zip with the expected header, and
# print the export date from its GENERATED_ON_<yyyymmdd>.txt. Nothing is unpacked: clickhouse-local
# reads each CSV straight out of the archive (`file('x.zip :: nodes-entities.csv')`).
icij_check_zip() {
    local zip="$1" f h gen list
    list="$(unzip -Z1 "$zip")" || die "could not list $zip"
    for f in "${!ICIJ_HEADERS[@]}"; do
        grep -qx "$f" <<<"$list" || die "$f is missing from the zip"
        h="$(ch_local --query "SELECT line FROM file('$zip :: $f', LineAsString) LIMIT 1" --output-format TSVRaw \
             | tr -d '\r\357\273\277')"
        [ "$h" = "${ICIJ_HEADERS[$f]}" ] || die "$f: unexpected header: $h"
    done
    gen="$(sed -n 's/^GENERATED_ON_\([0-9]\{8\}\)\.txt$/\1/p' <<<"$list" | head -n 1)"
    [ -n "$gen" ] || die "the zip has no GENERATED_ON_<date>.txt"
    printf '%s-%s-%s\n' "${gen:0:4}" "${gen:4:2}" "${gen:6:2}"
}

# icij_structure <file> -> 'c1 String, ...' with as many columns as its header
icij_structure() {
    local n; n="$(tr ',' '\n' <<<"${ICIJ_HEADERS[$1]}" | wc -l)"
    seq -s, 1 "$n" | sed -E 's/([0-9]+)/c\1 String/g; s/,/, /g'
}

# icij_col <file> <name> -> cN, the position of <name> in that file's header
icij_col() {
    local i=0 c
    while IFS= read -r c; do
        i=$((i + 1))
        [ "$c" != "$2" ] || { echo "c$i"; return 0; }
    done < <(tr ',' '\n' <<<"${ICIJ_HEADERS[$1]}")
    echo "''"
}

# Date32 from dd-MMM-yyyy or yyyy-mm-dd, NULL for anything else (`1996`, `OCT-2019`, `*`)
icij_date() {
    printf "if(match(%s, '^[0-9]{2}-[A-Za-z]{3}-[0-9]{4}\$'), toDate32(parseDateTime64InJodaSyntaxOrNull(%s, 'dd-MMM-yyyy', 'UTC')), toDate32OrNull(%s))" "$1" "$1" "$1"
}
icij_list() { printf "arrayFilter(x -> x != '', arrayMap(x -> trimBoth(x), splitByChar(';', %s)))" "$1"; }

# icij_nodes_select <zip> - one SELECT over the five node files in it
icij_nodes_select() {
    local zip="$1" f type parts=() c
    for f in nodes-entities.csv nodes-officers.csv nodes-intermediaries.csv nodes-addresses.csv nodes-others.csv; do
        type="${f#nodes-}"; type="${type%.csv}"
        case "$type" in entities) type=entity ;; officers) type=officer ;; intermediaries) type=intermediary ;;
                        addresses) type=address ;; others) type=other ;; esac
        c() { icij_col "$f" "$1"; }
        parts+=("SELECT
    toUInt64($(c node_id)) AS node_id,
    '$type' AS node_type,
    $(c name) AS name,
    $(c original_name) AS original_name,
    $(c former_name) AS former_name,
    $(c jurisdiction) AS jurisdiction,
    $(c jurisdiction_description) AS jurisdiction_description,
    $(c company_type) AS company_type,
    $(c type) AS other_type,
    $(c address) AS address,
    $(c internal_id) AS internal_id,
    $(icij_date "$(c incorporation_date)") AS incorporation_date,
    $(icij_date "$(c inactivation_date)") AS inactivation_date,
    $(icij_date "$(c struck_off_date)") AS struck_off_date,
    $(icij_date "$(c dorm_date)") AS dorm_date,
    $(icij_date "$(c closed_date)") AS closed_date,
    $(c status) AS status,
    $(c service_provider) AS service_provider,
    $(c ibcRUC) AS ibc_ruc,
    $(icij_list "$(c country_codes)") AS country_codes,
    $(icij_list "$(c countries)") AS countries,
    $(c sourceID) AS source_id,
    splitByString(' - ', $(c sourceID))[1] AS leak,
    $(c valid_until) AS valid_until,
    $(c note) AS note
FROM file('$zip :: $f', CSV, '$(icij_structure "$f")')")
    done
    unset -f c
    local i
    echo "SELECT * FROM ("
    printf '%s\n' "${parts[0]}"
    for ((i = 1; i < ${#parts[@]}; i++)); do printf 'UNION ALL\n%s\n' "${parts[$i]}"; done
    echo ") SETTINGS input_format_csv_skip_first_lines = 1"
}

# icij_relationships_select <zip>
icij_relationships_select() {
    local f=relationships.csv
    cat <<SQL
SELECT
    toUInt64(c1) AS node_id_start,
    toUInt64(c2) AS node_id_end,
    c3 AS rel_type,
    c4 AS link,
    c5 AS status,
    $(icij_date c6) AS start_date,
    $(icij_date c7) AS end_date,
    c6 AS start_date_text,
    c7 AS end_date_text,
    c8 AS source_id,
    splitByString(' - ', c8)[1] AS leak
FROM file('$1 :: $f', CSV, '$(icij_structure "$f")')
SETTINGS input_format_csv_skip_first_lines = 1
SQL
}

# icij_counts <zip> -> "<file>\t<records>" for every CSV, counted by clickhouse-local on its own,
# independently of the transform that loads them
icij_counts() {
    local f
    for f in "${!ICIJ_HEADERS[@]}"; do
        printf '%s\t%s\n' "$f" "$(ch_local --query "SELECT count() FROM file('$1 :: $f', CSV, '$(icij_structure "$f")') SETTINGS input_format_csv_skip_first_lines = 1")"
    done | sort
}

# icij_run [force] - rebuild both tables when the zip has changed
icij_run() {
    local force="${1:-0}" head lm etag size zip gen now staging qid rows staged counts last
    head="$(icij_head)" || die "could not HEAD $ICIJ_URL"
    IFS=$'\t' read -r lm etag size <<<"$head"
    last="$(ch_query "SELECT argMax(etag, loaded_at) FROM \`$DB\`.icij_offshore_leaks_files")"
    if [ "$force" != 1 ] && [ -n "$etag" ] && [ "$etag" = "$last" ]; then
        log "the export is unchanged (ETag $etag)"
        return 0
    fi

    zip="$WORK_DIR/src/full-oldb.zip"
    mkdir -p "$WORK_DIR/src"
    rm -f "$zip.part"
    log "fetching the export ($(numfmt --to=iec "$size"), Last-Modified $(date -u -d "@$lm" '+%F %T'))"
    curl -fsS --retry 5 --retry-delay 10 --max-time 3600 -A "$ICIJ_UA" -o "$zip.part" "$ICIJ_URL" \
        || die "download failed"
    [ "$(stat -c %s "$zip.part")" = "$size" ] || die "downloaded $(stat -c %s "$zip.part") bytes, the server said $size"
    mv "$zip.part" "$zip"
    gen="$(icij_check_zip "$zip")"
    log "export generated on $gen"
    counts="$WORK_DIR/counts.tsv"
    icij_counts "$zip" > "$counts"
    # 2,017,662 node records and 3,339,267 relationships in the 2026-11-26 export. The leaks are
    # closed and ICIJ has only ever added to the database.
    [ "$(awk -F'\t' '$1 ~ /^nodes-/ {s += $2} END {print s + 0}' "$counts")" -ge "${ICIJ_MIN_NODES:-1900000}" ] \
        || die "the export has far fewer nodes than it has ever had: $(tr '\n' ' ' < "$counts")"

    now="$(date -u +%s)"
    staging="$(create_staging icij_offshore_leaks_nodes)"
    qid="icij-nodes-$now"
    INSERT_QUERY_ID="$qid" ch_insert_local "$staging" "$(icij_nodes_select "$zip")" \
        || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$staging\`"; die "the node insert failed"; }
    staged="$(inserted_rows "$qid")"
    rows="$(ch_query "SELECT count() FROM \`$DB\`.\`$staging\`")"
    [ "$rows" = "$staged" ] || die "staged $rows nodes but the insert reports $staged"
    [ "$rows" = "$(awk -F'\t' '$1 ~ /^nodes-/ {s += $2} END {print s + 0}' "$counts")" ] \
        || die "staged $rows nodes, the files hold $(awk -F'\t' '$1 ~ /^nodes-/ {s += $2} END {print s + 0}' "$counts")"
    replace_from_staging icij_offshore_leaks_nodes "$staging"

    staging="$(create_staging icij_offshore_leaks_relationships)"
    qid="icij-relationships-$now"
    INSERT_QUERY_ID="$qid" ch_insert_local "$staging" "$(icij_relationships_select "$zip")" \
        || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$staging\`"; die "the relationship insert failed"; }
    staged="$(inserted_rows "$qid")"
    rows="$(ch_query "SELECT count() FROM \`$DB\`.\`$staging\`")"
    [ "$rows" = "$staged" ] || die "staged $rows relationships but the insert reports $staged"
    [ "$rows" = "$(awk -F'\t' '$1 == "relationships.csv" {print $2}' "$counts")" ] \
        || die "staged $rows relationships, the file holds $(awk -F'\t' '$1 == "relationships.csv" {print $2}' "$counts")"
    replace_from_staging icij_offshore_leaks_relationships "$staging"

    # After both swaps: a crash before this line costs a repeated build, never a double count.
    awk -F'\t' -v OFS='\t' -v lm="$(date -u -d "@$lm" '+%F %T')" -v etag="$etag" -v size="$size" \
        -v gen="$gen" -v now="$(date -u -d "@$now" '+%F %T')" \
        '{print $1, $2, gen, lm, etag, size, now}' "$counts" \
    | ch --query "INSERT INTO \`$DB\`.icij_offshore_leaks_files
                  (file_name, rows, generated_on, last_modified, etag, zip_bytes, loaded_at) FORMAT TabSeparated"
    log "loaded $(printf "%'d" "$(table_rows icij_offshore_leaks_nodes)") nodes and $(printf "%'d" "$(table_rows icij_offshore_leaks_relationships)") relationships from the $gen export"
}
