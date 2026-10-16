# CAIDA's public datasets: https://publicdata.caida.org/datasets/
#
# Everything here is anonymous HTTP - no login, no agreement. (CAIDA's restricted datasets, Ark
# traceroute and the UCSD network telescope among them, are not under publicdata and are not
# touched by this loader; their directories hold only a README and the acceptable-use PDF.)
#
#   as-relationships/serial-1/<date>.as-rel.txt.bz2        inferred AS relationships, 1998->
#   as-relationships/serial-2/<date>.as-rel2.txt.bz2       the second series, 2015-12->
#   as-organizations/<date>.as-org2info.txt.gz             AS -> organisation, monthly, 2004-04->
#   routing/routeviews-prefix2as/<y>/<m>/...pfx2as.gz      prefix -> origin AS, daily, 2005->
#   routing/routeviews6-prefix2as/<y>/<m>/...pfx2as.gz     the same for IPv6, 2007->
#   ixps/<y>/<m>/{ixs,ix-asns,ix-facilities,facilities,locations,organizations}_<ym>.jsonl
#
# Every output column of every SELECT below is aliased to its target name. ch_insert_local moves
# rows as FORMAT Native, which matches columns by *name*: an unaliased expression matches nothing
# and the insert lands no rows while exiting zero.

CAIDA_BASE="${CAIDA_BASE:-https://publicdata.caida.org/datasets}"
CAIDA_KINDS="${CAIDA_KINDS:-ixps as_organizations as_relationships_1 as_relationships_2 prefix2as_v4 prefix2as_v6}"
CAIDA_JOBS="${CAIDA_JOBS:-6}"
CAIDA_CURL=(curl -sS --fail --retry 5 --retry-delay 3 --max-time 900 -L)

caida_listing() {
    local url="$1"
    # Separate statements, deliberately: with `set -u` bash expands every word of a `local`
    # before it performs any of its assignments, so `local a="$1" b="$a"` is an
    # unbound-variable error - or worse, silently picks up a global of the same name.
    local cache="$STATE_DIR/listing-$(echo "$url" | tr -c 'a-zA-Z0-9' '-').html"
    if [ ! -s "$cache" ] || [ "$(( $(date +%s) - $(stat -c %Y "$cache") ))" -gt 86400 ]; then
        "${CAIDA_CURL[@]}" "$url" -o "$cache.tmp" 2>/dev/null || return 1
        mv "$cache.tmp" "$cache"
    fi
    cat "$cache"
}

# caida_units <kind> - the units of work for a kind, oldest first.
caida_units() {
    local kind="$1" y m
    case "$kind" in
        as_relationships_1)
            caida_listing "$CAIDA_BASE/as-relationships/serial-1/" | grep -oE '[0-9]{8}\.as-rel\.txt\.bz2' \
                | grep -oE '^[0-9]{8}' | sort -u || true ;;
        as_relationships_2)
            caida_listing "$CAIDA_BASE/as-relationships/serial-2/" | grep -oE '[0-9]{8}\.as-rel2\.txt\.bz2' \
                | grep -oE '^[0-9]{8}' | sort -u || true ;;
        as_organizations)
            caida_listing "$CAIDA_BASE/as-organizations/" | grep -oE '[0-9]{8}\.as-org2info\.txt\.gz' \
                | grep -oE '^[0-9]{8}' | sort -u || true ;;
        prefix2as_v4|prefix2as_v6)
            local dir; dir="$(caida_prefix2as_dir "$kind")"
            for y in $(caida_listing "$CAIDA_BASE/$dir/" | grep -oE 'href="[0-9]{4}/"' | grep -oE '[0-9]{4}' | sort -u); do
                for m in $(caida_listing "$CAIDA_BASE/$dir/$y/" | grep -oE 'href="[0-9]{2}/"' | grep -oE '[0-9]{2}' | sort -u); do
                    printf '%s%s\n' "$y" "$m"
                done
            done ;;
        ixps)
            # Quarterly snapshots live in ixps_v2/, monthly ones under ixps/<year>/<month>/.
            # Both are named <kind>_<YYYYMM>.jsonl, so the month is the unit either way.
            { caida_listing "$CAIDA_BASE/ixps/ixps_v2/" | grep -oE 'ixs_[0-9]{6}\.jsonl' | grep -oE '[0-9]{6}' || true
              for y in $(caida_listing "$CAIDA_BASE/ixps/" | grep -oE 'href="[0-9]{4}/"' | grep -oE '[0-9]{4}' | sort -u); do
                  caida_listing "$CAIDA_BASE/ixps/$y/" | grep -oE 'href="[0-9]{2}/"' | grep -oE '[0-9]{2}' \
                      | sed "s/^/$y/" || true
              done
            } | sort -u ;;
        *) die "unknown kind: $kind" ;;
    esac
}

caida_prefix2as_dir() {
    case "$1" in
        prefix2as_v4) echo routing/routeviews-prefix2as ;;
        prefix2as_v6) echo routing/routeviews6-prefix2as ;;
    esac
}

caida_ledger_days() {
    ch_query "SELECT arrayStringConcat(arrayMap(d -> formatDateTime(d, '%Y%m%d'), days), ' ')
              FROM \`$DB\`.caida_files FINAL WHERE kind = '$1' AND stem = '$2'" 2>/dev/null || true
}

# caida_ledger_write <kind> <stem> <rows> <days_sql> [add|set]
#
# 'add' is for prefix2as, where a month gains days over time and each call reports only the days it
# just fetched. 'set' is for the kinds whose unit is a single file, which is loaded whole every
# time: adding there triples the count of a unit run three times, and the monitor then reports a
# mismatch against a table that is perfectly correct. That is what happened to as_organizations.
caida_ledger_write() {
    local kind="$1" stem="$2" rows="$3" days_sql="$4" mode="${5:-set}" prev=0
    if [ "$mode" = add ]; then
        prev="$(ch_query "SELECT rows_loaded FROM \`$DB\`.caida_files FINAL
                          WHERE kind = '$kind' AND stem = '$stem'" 2>/dev/null)"
    fi
    ch_query "INSERT INTO \`$DB\`.caida_files (kind, stem, days, rows_loaded)
              SELECT '$kind', '$stem', arraySort(arrayDistinct([$days_sql])), ${prev:-0} + $rows" >/dev/null
}

days_sql_of() {
    local d out=""
    for d in "$@"; do
        [ -n "$d" ] || continue
        out="$out${out:+, }toDate('${d:0:4}-${d:4:2}-${d:6:2}')"
    done
    echo "$out"
}

################################################################################
# The loaders, one per kind.
################################################################################

# as-rel files are pipe separated with '#'-prefixed headers:
#   serial-1:  as1|as2|relationship            (-1 = as1 is as2's provider, 0 = peers)
#   serial-2:  as1|as2|relationship|source
caida_load_as_relationships() {
    local serial="$1" date="$2" url f qid rows
    # Separate statements: with `set -u`, bash expands every word of a `local` before it performs
    # any of its assignments, so `local a="$1" b="$a"` is an unbound-variable error, not a=1 b=1.
    local kind="as_relationships_$serial"
    if [ "$serial" = 1 ]; then url="$CAIDA_BASE/as-relationships/serial-1/$date.as-rel.txt.bz2"
    else                       url="$CAIDA_BASE/as-relationships/serial-2/$date.as-rel2.txt.bz2"; fi
    f="$WORK_DIR/$kind-$date.txt.bz2"
    "${CAIDA_CURL[@]}" "$url" -o "$f" 2>/dev/null || { warn "$kind $date: not fetched"; return 1; }

    qid="caida-$kind-$date-$(date -u +%s)"
    if ! INSERT_QUERY_ID="$qid" ch_insert_local caida_as_relationships "
        WITH splitByChar('|', line) AS p
        SELECT toUInt8($serial) AS serial,
               toUInt32OrZero(p[1]) AS as1,
               toUInt32OrZero(p[2]) AS as2,
               toDate(parseDateTimeBestEffortOrZero('$date')) AS snapshot_date,
               toInt8OrZero(p[3]) AS relationship,
               if(length(p) >= 4, p[4], '') AS source
        FROM file('$f', LineAsString)
        WHERE line NOT LIKE '#%' AND length(p) >= 3"; then
        warn "$kind $date: insert failed"; drop_parts_of caida_as_relationships "$qid"; rm -f "$f"; return 1
    fi
    rows="$(inserted_rows "$qid")"
    caida_ledger_write "$kind" "$date" "$rows" "$(days_sql_of "$date")"
    rm -f "$f"
    log "$kind $date: $(printf "%'d" "$rows") rows"
}

# as-org2info is two sections in one file, each introduced by its own "# format:" line:
#
#   # format:org_id|changed|org_name|country|source
#   ...organisations...
#   # format:aut|changed|aut_name|org_id|opaque_id|source      (six fields, from ~2010)
#   # format:aut|changed|aut_name|org_id|source                (five fields, before that)
#   ...ASes...
#
# The sections are split on those marker lines, which is what the file actually encodes. Telling
# them apart by field count instead looks like it works - and does, for the modern files, where the
# AS rows have six fields and the organisation rows five. It is wrong for everything before about
# 2010, where the AS section has no opaque_id and both sections are five fields wide: the AS half
# then matches nothing, the insert lands no rows, and the unit fails with "No data to insert".
# That was 34 of the 98 files.
caida_load_as_organizations() {
    local date="$1" f dir qid rows_a rows_o
    dir="$WORK_DIR/asorg-$date"; rm -rf "$dir"; mkdir -p "$dir"
    f="$dir/all.txt.gz"
    "${CAIDA_CURL[@]}" "$CAIDA_BASE/as-organizations/$date.as-org2info.txt.gz" -o "$f" 2>/dev/null \
        || { warn "as_organizations $date: not fetched"; rm -rf "$dir"; return 1; }

    gunzip -c "$f" | awk -v orgs="$dir/orgs.txt" -v ases="$dir/ases.txt" '
        /^# format:aut/ { section = "aut"; next }
        /^# format:org/ { section = "org"; next }
        /^#/            { next }
        section == "aut" { print > ases; next }
        section == "org" { print > orgs }' || {
        warn "as_organizations $date: could not be split"; rm -rf "$dir"; return 1; }
    [ -s "$dir/ases.txt" ] && [ -s "$dir/orgs.txt" ] || {
        warn "as_organizations $date: a section is empty"; rm -rf "$dir"; return 1; }

    qid="caida-asorg-$date-$(date -u +%s)"
    # The opaque id is the fifth field only when there are six; in the older five-field layout the
    # fifth field is the source and there is no opaque id at all.
    if ! INSERT_QUERY_ID="$qid" ch_insert_local caida_as_organizations "
        WITH splitByChar('|', line) AS p
        SELECT toUInt32OrZero(p[1]) AS asn,
               toDate(parseDateTimeBestEffortOrZero('$date')) AS snapshot_date,
               p[3] AS as_name, p[4] AS org_id,
               if(length(p[2]) = 8, toDate(parseDateTimeBestEffortOrNull(p[2])), NULL) AS changed,
               if(length(p) >= 6, p[5], '') AS opaque_id,
               if(length(p) >= 6, p[6], p[5]) AS source
        FROM file('$dir/ases.txt', LineAsString)
        WHERE length(p) >= 5"; then
        warn "as_organizations $date: AS section failed"; drop_parts_of caida_as_organizations "$qid"
        rm -rf "$dir"; return 1
    fi
    rows_a="$(inserted_rows "$qid")"

    local qido="caida-org-$date-$(date -u +%s)"
    if ! INSERT_QUERY_ID="$qido" ch_insert_local caida_organizations "
        WITH splitByChar('|', line) AS p
        SELECT p[1] AS org_id,
               toDate(parseDateTimeBestEffortOrZero('$date')) AS snapshot_date,
               p[3] AS org_name, p[4] AS country,
               if(length(p[2]) = 8, toDate(parseDateTimeBestEffortOrNull(p[2])), NULL) AS changed,
               p[5] AS source
        FROM file('$dir/orgs.txt', LineAsString)
        WHERE length(p) >= 5"; then
        warn "as_organizations $date: organisation section failed"
        drop_parts_of caida_organizations "$qido"
        drop_parts_of caida_as_organizations "$qid"
        rm -rf "$dir"; return 1
    fi
    rows_o="$(inserted_rows "$qido")"
    caida_ledger_write as_organizations "$date" "$((rows_a + rows_o))" "$(days_sql_of "$date")"
    rm -rf "$dir"
    log "as_organizations $date: $(printf "%'d" "$rows_a") ASes, $(printf "%'d" "$rows_o") organisations"
}

# prefix2as: "<prefix>\t<length>\t<origin>", one file a day. A month is the unit; the ledger
# names the days, so the current month comes back for its new days without re-reading the rest.
caida_load_prefix2as() {
    local kind="$1" ym="$2" family dir have day url dd dir_local fetched=() n rows
    family=$([ "$kind" = prefix2as_v4 ] && echo 4 || echo 6)
    dir="$(caida_prefix2as_dir "$kind")"
    have="$(caida_ledger_days "$kind" "$ym")"
    dir_local="$WORK_DIR/$kind-$ym"; rm -rf "$dir_local"; mkdir -p "$dir_local"

    # The file names carry a build time as well as a date and it is not always 1200, so the day's
    # file is found from the month listing rather than constructed.
    while IFS= read -r name; do
        day="$(grep -oE '[0-9]{8}' <<<"$name" | head -1)"
        [ -n "$day" ] || continue
        [[ " $have " == *" $day "* ]] && continue
        # One day can have several builds; the first listed is enough and a second would double it.
        [ -e "$dir_local/$day.pfx2as.gz" ] && continue
        if "${CAIDA_CURL[@]}" "$CAIDA_BASE/$dir/${ym:0:4}/${ym:4:2}/$name" -o "$dir_local/$day.pfx2as.gz" 2>/dev/null; then
            fetched+=("$day")
        else
            rm -f "$dir_local/$day.pfx2as.gz"
        fi
    done < <(caida_listing "$CAIDA_BASE/$dir/${ym:0:4}/${ym:4:2}/" | grep -oE '[a-z0-9-]+\.pfx2as\.gz' | sort -u)

    n=${#fetched[@]}
    [ "$n" -gt 0 ] || { rm -rf "$dir_local"; return 0; }

    local qid="caida-$kind-$ym-$(date -u +%s)"
    if ! INSERT_QUERY_ID="$qid" ch_insert_local caida_prefix2as "
        SELECT toIPv6(if(position(c1, ':') > 0, c1, '::ffff:' || c1)) AS prefix_ip,
               toUInt8OrZero(c2) AS prefix_length,
               toDate(parseDateTimeBestEffortOrZero(extract(_file, '[0-9]{8}'))) AS snapshot_date,
               toUInt8($family) AS family,
               -- Multi-origin prefixes are written '1234_5678' (an AS set) or '1234,5678'.
               arrayFilter(x -> x != 0, arrayMap(s -> toUInt32OrZero(s), splitByRegexp('[_,]', c3))) AS asns,
               c3 AS origin
        FROM file('$dir_local/*.pfx2as.gz', TSV, 'c1 String, c2 String, c3 String')
        WHERE c1 != '' AND c2 != ''"; then
        warn "$kind $ym: insert failed"; drop_parts_of caida_prefix2as "$qid"; rm -rf "$dir_local"; return 1
    fi
    rows="$(inserted_rows "$qid")"
    caida_ledger_write "$kind" "$ym" "$rows" "$(days_sql_of "${fetched[@]}" $have)" add
    rm -rf "$dir_local"
    log "$kind $ym: $n new day(s), $(printf "%'d" "$rows") rows"
}

# The IXP snapshot: six JSONL files that have to be loaded together, because they are one join.
#
# Each file begins with a '#'-prefixed provenance line, which is not JSON and which makes
# JSONEachRow refuse the whole file. The rows are therefore read as LineAsString and the fields
# pulled out with JSONExtract: that skips the header with a WHERE, and it also absorbs the schema
# drift between 2018 and now - a key the snapshot does not have reads as a default instead of
# changing the inferred structure.
caida_load_ixps() {
    local ym="$1" dir base f total=0 qid
    local snapshot="${ym:0:4}-${ym:4:2}-01"
    dir="$WORK_DIR/ixps-$ym"; rm -rf "$dir"; mkdir -p "$dir"

    # Quarterly snapshots are in ixps_v2/, monthly ones under ixps/<year>/<month>/. The 202501
    # snapshot exists twice, plain and _FIXED; the fixed one is the one to take.
    for base in "$CAIDA_BASE/ixps/${ym:0:4}/${ym:4:2}" "$CAIDA_BASE/ixps/ixps_v2"; do
        for f in ixs ix-asns ix-facilities facilities locations organizations; do
            [ -s "$dir/$f.jsonl" ] && continue
            "${CAIDA_CURL[@]}" "$base/${f}_${ym}_FIXED.jsonl" -o "$dir/$f.jsonl" 2>/dev/null \
                || "${CAIDA_CURL[@]}" "$base/${f}_${ym}.jsonl" -o "$dir/$f.jsonl" 2>/dev/null \
                || rm -f "$dir/$f.jsonl"
        done
    done
    [ -s "$dir/ixs.jsonl" ] || { rm -rf "$dir"; return 0; }

    load_json() { # load_json <table> <file> <SELECT body>
        local table="$1" file="$2" body="$3"
        [ -s "$dir/$file" ] || return 0
        qid="caida-ixps-$table-$ym-$(date -u +%s)"
        if ! INSERT_QUERY_ID="$qid" ch_insert_local "$table" "
            SELECT $body FROM file('$dir/$file', LineAsString) WHERE line NOT LIKE '#%'"; then
            warn "ixps $ym: $table failed"; drop_parts_of "$table" "$qid"; return 1
        fi
        total=$((total + $(inserted_rows "$qid")))
    }

    load_json caida_ixps ixs.jsonl "
        toUInt32(JSONExtractUInt(line, 'ix_id')) AS ix_id, toDate('$snapshot') AS snapshot,
        JSONExtractString(line, 'name') AS name,
        JSONExtractString(line, 'region') AS region,
        JSONExtractString(line, 'country') AS country,
        JSONExtractString(line, 'city') AS city,
        JSONExtractInt(line, 'geo_id') AS geo_id,
        JSONExtract(line, 'alternatenames', 'Array(String)') AS alternatenames,
        JSONExtract(line, 'sources', 'Array(String)') AS sources,
        JSONExtract(line, 'prefixes', 'ipv4', 'Array(String)') AS prefixes_v4,
        JSONExtract(line, 'prefixes', 'ipv6', 'Array(String)') AS prefixes_v6,
        JSONExtractInt(line, 'pch_id') AS pch_id,
        JSONExtractInt(line, 'pdb_id') AS pdb_id,
        JSONExtractInt(line, 'pdb_org_id') AS pdb_org_id,
        JSONExtractInt(line, 'org_id') AS org_id,
        JSONExtractString(line, 'url') AS url" || { rm -rf "$dir"; return 1; }
    load_json caida_ixp_members ix-asns.jsonl "
        toUInt32(JSONExtractUInt(line, 'asn')) AS asn,
        toUInt32(JSONExtractUInt(line, 'ix_id')) AS ix_id, toDate('$snapshot') AS snapshot,
        JSONExtract(line, 'ipv4', 'Array(String)') AS ipv4,
        JSONExtract(line, 'ipv6', 'Array(String)') AS ipv6" || { rm -rf "$dir"; return 1; }
    load_json caida_ixp_facilities ix-facilities.jsonl "
        toUInt32(JSONExtractUInt(line, 'ix_id')) AS ix_id,
        toUInt32(JSONExtractUInt(line, 'fac_id')) AS fac_id, toDate('$snapshot') AS snapshot"
    load_json caida_facilities facilities.jsonl "
        toUInt32(JSONExtractUInt(line, 'fac_id')) AS fac_id, toDate('$snapshot') AS snapshot,
        JSONExtractString(line, 'name') AS name,
        JSONExtractString(line, 'city') AS city,
        JSONExtractString(line, 'country') AS country,
        JSONExtractString(line, 'region') AS region,
        JSONExtractFloat(line, 'latitude') AS latitude,
        JSONExtractFloat(line, 'longitude') AS longitude,
        JSONExtractInt(line, 'geo_id') AS geo_id,
        JSONExtract(line, 'sources', 'Array(String)') AS sources"
    load_json caida_locations locations.jsonl "
        JSONExtractInt(line, 'geo_id') AS geo_id, toDate('$snapshot') AS snapshot,
        JSONExtractString(line, 'name') AS name,
        JSONExtractString(line, 'asciiname') AS asciiname,
        JSONExtractString(line, 'country_code') AS country_code,
        JSONExtractFloat(line, 'latitude') AS latitude,
        JSONExtractFloat(line, 'longitude') AS longitude,
        JSONExtractInt(line, 'population') AS population,
        JSONExtractString(line, 'feature_class') AS feature_class,
        JSONExtractString(line, 'feature_code') AS feature_code,
        JSONExtract(line, 'alternatenames', 'Array(String)') AS alternatenames"
    load_json caida_facility_organizations organizations.jsonl "
        JSONExtractInt(line, 'org_id') AS org_id, toDate('$snapshot') AS snapshot,
        JSONExtractString(line, 'name') AS name,
        JSONExtractString(line, 'address') AS address,
        JSONExtractString(line, 'city') AS city,
        JSONExtractString(line, 'state') AS state,
        JSONExtractString(line, 'zipcode') AS zipcode,
        JSONExtractString(line, 'country') AS country,
        JSONExtractString(line, 'url') AS url,
        JSONExtractInt(line, 'pdb_org_id') AS pdb_org_id"

    caida_ledger_write ixps "$ym" "$total" "$(days_sql_of "${ym}01")"
    rm -rf "$dir"
    log "ixps $ym: $(printf "%'d" "$total") rows across six tables"
}

# caida_load_unit <kind> <stem>
caida_load_unit() {
    case "$1" in
        as_relationships_1) caida_load_as_relationships 1 "$2" ;;
        as_relationships_2) caida_load_as_relationships 2 "$2" ;;
        as_organizations)   caida_load_as_organizations "$2" ;;
        prefix2as_v4|prefix2as_v6) caida_load_prefix2as "$1" "$2" ;;
        ixps)               caida_load_ixps "$2" ;;
        *) die "unknown kind: $1" ;;
    esac
}
