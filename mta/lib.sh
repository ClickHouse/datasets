# Shared by mta/populate and mta/monitor. Source after lib/common.sh and dataset_init.
#
# The MTA publishes its open data on data.ny.gov (Socrata). Every table here but the turnstiles is
# built from one or more data.ny.gov datasets: a series the MTA splits by year ("Subway Hourly
# Ridership: 2017-2019", "2020-2024", "Beginning 2025") is one table, so the year datasets of a table
# must not share a month - mta_plan stops if they do.
#
# The unit of work is one month of one dataset, fetched with a $where on the table's time column -
# or the whole dataset for a table without one. Socrata says how many rows each month has
# (date_trunc_ym ... $group), the unit is staged on its own, checked against that count, and only
# then moved in, after deleting whatever the table already held for the month; the ledger,
# mta_units, is written last. So a month that changed at the source, or a run that died between the
# move and the ledger, both come back as pending and are replaced, never appended twice.
#
# A dataset is counted again only when its rowsUpdatedAt has moved since mta_sources recorded it as
# loaded in full (mta_record_sources, after the load). What that does not catch: a
# month whose rows were edited without the count changing. A table loaded whole is reloaded every
# time its dataset's rowsUpdatedAt moves, so that does not apply to them.

MTA_SODA="https://data.ny.gov"
MTA_JOBS="${MTA_JOBS:-4}"

# table <TAB> time column, or - for a table loaded whole <TAB> data.ny.gov dataset ids
MTA_TABLES="$(cat <<'EOF'
mta_subway_hourly_ridership	transit_timestamp	t69i-h2me wujg-7c2s 5wq4-mkjj
mta_bus_hourly_ridership	transit_timestamp	98u6-vmgs kv7t-n8in gxb3-akrn
mta_subway_od_ridership	timestamp	rapa-97zv nqnz-e9z9 uhf3-t34z jsu2-fbtj y2qv-fytt 28vm-gjqr
mta_subway_schedules	service_date	y63v-kht3 rq86-r8pt 7pnn-mafy ebrw-j62c q9nv-uegs g8es-h7gb
mta_bus_schedules	schedule_date	d6ix-pek4 w6dm-6y5c x5mx-4rfs udt9-hvjq t4bz-xqa9 4fnn-qsea
mta_bus_stop_ridership	month	fvdm-uavx
mta_bus_segment_speeds	timestamp	58t6-89vi kufs-yh3x
mta_bridge_tunnel_crossings	transit_timestamp	ebfx-2m7v
mta_bridge_tunnel_reconciled_crossings	transit_timestamp	rtih-nq26
mta_bridge_tunnel_hourly_traffic	date	qzve-kjga
mta_congestion_zone_entries	toll_date	t6yz-b64h
mta_railroad_ticket_sales	date	5ypk-fceg
mta_lirr_occupancy	service_date	hb2b-cimm
mta_customer_feedback	created_at	nh7m-at3e
mta_service_alerts	date	3h5b-5ktz 7kct-peq7
mta_subway_stations	-	39hk-dx4f
mta_subway_station_complexes	-	4ta5-wz5s
mta_bus_stops	-	2ucp-7wg5
mta_bus_routes	-	bzwk-3hb4
mta_rail_stations	-	wxmd-5cpm
mta_subway_station_monthly_ridership	-	ak4z-sape
mta_daily_ridership	-	sayj-mze2
mta_monthly_ridership	-	xfre-bxip
EOF
)"

# Table columns named differently at the source: table.column=field
MTA_RENAMES="mta_lirr_occupancy.trip_destination_station_name=trip_destination_station_1"

# Source columns no table keeps, by Socrata type: a point repeats the latitude and longitude columns
# beside it. Any other source column a table lacks stops the load, so a column the MTA adds is
# noticed rather than dropped.
MTA_DROPPED_TYPES="point"

mta_table_ids()  { awk -F'\t' -v t="$1" '$1 == t {print $3}' <<<"$MTA_TABLES"; }
mta_table_time() { awk -F'\t' -v t="$1" '$1 == t {print $2}' <<<"$MTA_TABLES"; }
mta_tables()     { cut -f1 <<<"$MTA_TABLES"; }

# mta_curl <url> [curl args...]: GET with retries; fails on any HTTP error, so a throttled or failing
# request can never pass for an empty answer.
mta_curl() {
    local url="$1"; shift
    curl -sSf --retry 8 --retry-all-errors --retry-delay 20 --connect-timeout 60 -G "$url" "$@"
}

# mta_meta <id>: the dataset's metadata as JSON, cached for the run in $WORK_DIR/meta.
mta_meta() {
    local f="$WORK_DIR/meta/$1.json"
    if [ ! -s "$f" ]; then
        mkdir -p "$WORK_DIR/meta"
        mta_curl "$MTA_SODA/api/views/$1.json" --max-time 300 > "$f.tmp" && mv "$f.tmp" "$f"
    fi
    cat "$f"
}

# mta_meta_field <id> <python expression over m>
mta_meta_field() { mta_meta "$1" | python3 -I -c "import json, sys; m = json.load(sys.stdin); print($2)"; }

# mta_source_columns <id>: field <TAB> Socrata type, one per line, without the system columns.
mta_source_columns() {
    mta_meta "$1" | python3 -I -c '
import json, sys
for c in json.load(sys.stdin)["columns"]:
    if not c["fieldName"].startswith(":"):
        print(c["fieldName"] + "\t" + c["dataTypeName"])'
}

# mta_table_columns <table>: column <TAB> type, in table order.
mta_table_columns() {
    ch_query "SELECT name, type FROM system.columns WHERE database = '$DB' AND table = '$1' ORDER BY position FORMAT TSVRaw"
}

mta_field() {
    local r
    r="$(tr ' ' '\n' <<<"$MTA_RENAMES" | awk -F= -v k="$1.$2" '$1 == k {print $2}')"
    echo "${r:-$2}"
}

# mta_expr <type> <column reference>: the conversion of a CSV string to the table's type. Strict on
# purpose - an integer column that receives 1.5, an unparseable date, a 'yes' in a Bool, an empty
# value in a column that is not Nullable: each fails the unit instead of becoming a zero.
mta_expr() {
    local type="$1" x="$2" inner tz
    case "$type" in
        Nullable\(*)
            inner="${type#Nullable(}"; inner="${inner%)}"
            echo "if($x = '', NULL, $(mta_expr "$inner" "$x"))" ;;
        Array\(Nullable\(*)
            # A numpy array printed as text: ['21' '18' 'Null' ...]. Every token becomes an element,
            # so an unknown one is a NULL in its place rather than a shorter array.
            inner="${type#Array(Nullable(}"; inner="${inner%))}"
            echo "arrayMap(v -> if(v IN ('Null', 'None', 'nan', 'NaN'), NULL, $(mta_expr "$inner" v)), extractAll($x, '[A-Za-z0-9.+-]+'))" ;;
        String|LowCardinality\(String\)) echo "$x" ;;
        Bool) echo "CAST($x, 'Bool')" ;;
        Date) echo "toDate(parseDateTime(left($x, 10), '%Y-%m-%d', 'UTC'))" ;;
        DateTime\(*)
            tz="$(sed -E "s/^DateTime\('([^']+)'\)$/\1/" <<<"$type")"
            echo "parseDateTime(left($x, 19), '%Y-%m-%dT%H:%i:%s', '$tz')" ;;
        Float64) echo "toFloat64($x)" ;;
        UInt*|Int*) echo "if(match($x, '^-?[0-9]+\$'), accurateCast(toInt128($x), '$type'), accurateCast(toFloat64($x), '$type'))" ;;
        MultiLineString) echo "readWKTMultiLineString($x)" ;;
        *) die "mta_expr: no conversion for type $type" ;;
    esac
}

# mta_check_columns <table> <id>: every table column but those another year's dataset supplies is at
# the source, and every source column is in the table unless its type is one dropped on purpose.
# Prints the fields this source has, in table order, comma-separated.
mta_check_columns() {
    local t="$1" id="$2" src cols name type field have=() extra
    src="$(mta_source_columns "$id")"
    [ -n "$src" ] || die "$id: no columns in its metadata"
    cols="$(mta_table_columns "$t")"
    while IFS=$'\t' read -r name type; do
        field="$(mta_field "$t" "$name")"
        if awk -F'\t' -v f="$field" '$1 == f {found = 1} END {exit !found}' <<<"$src"; then
            have+=("$field")
        elif [[ "$type" != Nullable* && "$type" != String && "$type" != "LowCardinality(String)" ]] || [ "$(wc -w <<<"$(mta_table_ids "$t")")" -eq 1 ]; then
            die "$t: column $name ($field) is not in $id"
        fi
    done <<<"$cols"
    extra="$(awk -F'\t' -v keep="$(IFS=,; echo "${have[*]}")" -v drop="$MTA_DROPPED_TYPES" '
        BEGIN {n = split(keep, k, ","); for (i = 1; i <= n; i++) kept[k[i]] = 1; m = split(drop, d, " "); for (i = 1; i <= m; i++) dropped[d[i]] = 1}
        !($1 in kept) && !($2 in dropped) {print $1 " (" $2 ")"}' <<<"$src")"
    [ -z "$extra" ] || die "$t: $id has columns the table lacks: $(tr '\n' ' ' <<<"$extra")"
    (IFS=,; echo "${have[*]}")
}

# mta_month_counts <table> <id>: month <TAB> rows at the source; 1970-01-01 <TAB> rows for a table
# loaded whole.
mta_month_counts() {
    local t="$1" id="$2" tc
    tc="$(mta_table_time "$t")"
    if [ "$tc" = - ]; then
        printf '1970-01-01\t%s\n' "$(mta_curl "$MTA_SODA/resource/$id.json" --max-time 1800 --data-urlencode '$select=count(*) AS n' \
            | python3 -I -c 'import json, sys; print(json.load(sys.stdin)[0]["n"])')"
        return
    fi
    mta_curl "$MTA_SODA/resource/$id.json" --max-time 3600 \
        --data-urlencode "\$select=date_trunc_ym(\`$tc\`) AS m, count(*) AS n" \
        --data-urlencode '$group=m' --data-urlencode '$order=m' --data-urlencode '$limit=100000' \
        | python3 -I -c '
import json, sys
for r in json.load(sys.stdin):
    if "m" not in r:
        sys.exit("rows with no %s: %s" % (sys.argv[1], r["n"]))
    print(r["m"][:10] + "\t" + r["n"])' "$tc"
}


# mta_plan_source <table> <id>: what one dataset holds and which of it needs loading, one line each:
#   survey  <table> <id> <month> <rows> <rowsUpdatedAt>   every month the source has
#   socrata <table> <id> <month> <rows> <rowsUpdatedAt>   a unit to load
# Nothing at all when mta_sources says the dataset was loaded whole at its current rowsUpdatedAt and
# the ledger still adds up to it.
mta_plan_source() {
    local t="$1" id="$2" updated loaded counts tablec gone tc
    updated="$(mta_meta_field "$id" 'm["rowsUpdatedAt"]')"
    tc="$(mta_table_time "$t")"
    mta_check_columns "$t" "$id" > /dev/null
    loaded="$(ch_query "SELECT month, rows FROM \`$DB\`.mta_units FINAL WHERE table_name = '$t' AND source_id = '$id' ORDER BY month FORMAT TSV")"
    # MTA_RECOUNT=1 counts at the source anyway.
    if [ "${MTA_RECOUNT:-0}" != 1 ] && [ "$(ch_query "
            SELECT count() FROM \`$DB\`.mta_sources FINAL
            WHERE table_name = '$t' AND source_id = '$id' AND toUnixTimestamp(rows_updated_at) = $updated
              AND rows = (SELECT sum(rows) FROM \`$DB\`.mta_units FINAL WHERE table_name = '$t' AND source_id = '$id')")" = 1 ]; then
        return 0
    fi
    counts="$(mta_month_counts "$t" "$id")"
    [ -n "$counts" ] || die "$t: $id returned no counts"
    gone="$(cut -f1 <<<"$loaded" | grep -v -x -F -f <(cut -f1 <<<"$counts") || true)"
    [ -z "$gone" ] || die "$t: $id no longer has the month(s) $(tr '\n' ' ' <<<"$gone")that the ledger records; not a decision for a cron job"
    if [ "$tc" = - ]; then
        tablec="$(printf '1970-01-01\t%s' "$(table_rows "$t")")"
    else
        tablec="$(ch_query "SELECT toStartOfMonth(\`$tc\`) AS m, count() FROM \`$DB\`.\`$t\` GROUP BY m ORDER BY m FORMAT TSV")"
    fi
    awk -F'\t' -v t="$t" -v id="$id" -v u="$updated" -v whole="$([ "$tc" = - ] && echo 1 || echo 0)" -v led_f=/dev/fd/3 -v tab_f=/dev/fd/4 '
        BEGIN {
            while ((getline l < led_f) > 0) {split(l, a, "\t"); led[a[1]] = a[2]}
            while ((getline l < tab_f) > 0) {split(l, a, "\t"); tab[a[1]] = a[2]}
        }
        {
            m = $1; n = $2
            print "survey", t, id, m, n, u
            # A whole table is reloaded whenever its dataset moved; a month only when a count differs,
            # in the ledger or in the table.
            if (whole || !(m in led) || led[m] != n || tab[m] != n) print "socrata", t, id, m, n, u
        }' 3< <(printf '%s\n' "$loaded") 4< <(printf '%s\n' "$tablec") <<<"$counts"
}

# mta_plan <out>: every pending unit of every table, into <out>; each surveyed dataset's months and
# counts into $WORK_DIR/surveys/<table>.<id>, for mta_record_sources after the load.
mta_plan() {
    local out="$1" dir t id dup
    dir="$(mktemp -d "$WORK_DIR/plan.XXXXXX")"
    rm -rf "$WORK_DIR/surveys"; mkdir -p "$WORK_DIR/surveys"
    for t in ${MTA_ONLY:-$(mta_tables)}; do
        for id in $(mta_table_ids "$t"); do echo "$t $id"; done
    done | DATASETS_NO_LOCK=1 xargs -P "$MTA_JOBS" -L1 "$SCRIPT_PATH" --plan "$dir"
    for t in ${MTA_ONLY:-$(mta_tables)}; do
        for id in $(mta_table_ids "$t"); do
            [ -f "$dir/$t.$id" ] || die "$t: planning $id failed"
            awk '$1 == "survey"' "$dir/$t.$id" > "$WORK_DIR/surveys/$t.$id"
            [ -s "$WORK_DIR/surveys/$t.$id" ] || rm -f "$WORK_DIR/surveys/$t.$id"
        done
        [ "$(mta_table_time "$t")" != - ] || continue
        # Year datasets of one table must not share a month: a month is deleted and reloaded whole.
        dup="$(cat "$dir/$t".* | awk '$1 == "survey" {print $4}' | sort | uniq -d | head -3)"
        [ -z "$dup" ] || die "$t: more than one dataset has rows in $(tr '\n' ' ' <<<"$dup")"
    done
    cat "$dir"/* | awk '$1 == "socrata"' > "$out"
    rm -rf "$dir"
}

# mta_record_sources: for each dataset surveyed by this run whose every month is now in the ledger
# with the count the survey found, record it in mta_sources as loaded at that rowsUpdatedAt; the next
# run then leaves it alone until it moves. A dataset with a unit that failed is not recorded, and so
# is surveyed again next time.
mta_record_sources() {
    local f t id u want have
    for f in "$WORK_DIR"/surveys/*; do
        [ -e "$f" ] || continue
        read -r _ t id _ _ u < "$f"
        want="$(awk '{print $4 "\t" $5}' "$f" | sort)"
        have="$(ch_query "SELECT month, rows FROM \`$DB\`.mta_units FINAL WHERE table_name = '$t' AND source_id = '$id' FORMAT TSV" | sort)"
        if [ "$want" = "$have" ]; then
            printf '%s\t%s\t%s\t%s\n' "$t" "$id" "$u" "$(awk '{s += $5} END {print s + 0}' "$f")" \
                | ch --query "INSERT INTO \`$DB\`.mta_sources (table_name, source_id, rows_updated_at, rows) FORMAT TSV"
        else
            warn "$t: $id is not complete in the ledger; it will be surveyed again next run"
        fi
        rm -f "$f"
    done
}

mta_staging_name() { echo "${1}_u_${2//-/_}_${3//-/}"; }

# mta_unit_count <table> <id> <month>: the rows the source has for one unit now.
mta_unit_count() {
    local t="$1" id="$2" m="$3" tc next args=()
    tc="$(mta_table_time "$t")"
    if [ "$tc" != - ]; then
        next="$(sql_scalar "toDate('$m') + INTERVAL 1 MONTH")"
        args+=(--data-urlencode "\$where=\`$tc\` >= '${m}T00:00:00' AND \`$tc\` < '${next}T00:00:00'")
    fi
    mta_curl "$MTA_SODA/resource/$id.json" --max-time 1800 --data-urlencode '$select=count(*) AS n' ${args[@]+"${args[@]}"} \
        | python3 -I -c 'import json, sys; print(json.load(sys.stdin)[0]["n"])'
}

# mta_load_unit <table> <id> <month> <rows> <rowsUpdatedAt>
mta_load_unit() {
    local t="$1" id="$2" m="$3" want="$4" updated="$5" tc fields s file next where select structure header got have i n e name type
    tc="$(mta_table_time "$t")"
    fields="$(mta_check_columns "$t" "$id")"
    s="$(mta_staging_name "$t" "$id" "$m")"
    file="$WORK_DIR/$s.csv"
    local args=(--max-time 21600 --data-urlencode "\$select=$(sed 's/\([^,]*\)/`\1`/g' <<<"$fields")" --data-urlencode '$limit=2000000000')
    if [ "$tc" != - ]; then
        next="$(sql_scalar "toDate('$m') + INTERVAL 1 MONTH")"
        args+=(--data-urlencode "\$where=\`$tc\` >= '${m}T00:00:00' AND \`$tc\` < '${next}T00:00:00'")
    fi
    # A month of bus schedules is 2-3 GB of CSV; a failed unit must not leave it behind.
    trap "rc=\$?; rm -f '$file'; [ \$rc -eq 0 ] || log \"exited with code \$rc\"" EXIT

    # The SELECT: each table column from its field, or the type's default where this year's
    # dataset does not have the column.
    n="$(tr ',' '\n' <<<"$fields" | wc -l)"
    structure="$(seq 1 "$n" | sed 's/.*/c& String/' | paste -sd,)"
    select="$(while IFS=$'\t' read -r name type; do
        i="$(tr ',' '\n' <<<"$fields" | grep -n -x -F "$(mta_field "$t" "$name")" | cut -d: -f1)" || true
        if [ -n "$i" ]; then
            # mta_expr dies inside this subshell on a type it cannot convert; that must end the unit.
            e="$(mta_expr "$type" "c$i")" && [ -n "$e" ] || exit 1
            echo "$e AS \`$name\`"
        else
            echo "defaultValueOfTypeName('$type') AS \`$name\`"
        fi
    done < <(mta_table_columns "$t") | paste -sd,)"

    # data.ny.gov sometimes ends a long response early while curl still reports success: 17 of the
    # first 1,997 units came back short, cut at a row boundary or in the middle of a row. Either is
    # fetched again, up to MTA_TRIES times; a complete file that fails to parse is a real error.
    local attempt=0 tries="${MTA_TRIES:-4}" now
    while :; do
        attempt=$((attempt + 1))
        log "$t: fetching $id ${m/1970-01-01/(whole)}, $want rows (attempt $attempt)"
        mta_curl "$MTA_SODA/resource/$id.csv" "${args[@]}" -o "$file" || die "$t: $id $m: download failed"
        header="$(head -1 "$file" | tr -d '"\r')"
        [ "$header" = "$fields" ] || die "$t: $id $m: the CSV header [$header] is not the columns asked for [$fields]"
        if [ "$(tail -c 1 "$file" | od -An -tx1 | tr -d ' \n')" != 0a ]; then
            [ "$attempt" -lt "$tries" ] || die "$t: $id $m: the response was cut off in the middle of a row $attempt times"
            warn "$t: $id $m: the response was cut off in the middle of a row (attempt $attempt); fetching it again"
            continue
        fi
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\` $DROP_LIMITS"
        s="$(create_staging "$t" "$s")"
        ch_insert_local "$s" "SELECT $select FROM file('$file', CSV, '$structure')" \
            --input_format_csv_skip_first_lines 1 --input_format_csv_allow_variable_number_of_columns 0 \
            || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"; die "$t: $id $m: insert failed"; }
        got="$(table_rows "$s")"
        [ "$got" != "$want" ] || break
        # A live dataset can move between the survey and the fetch, which in a backfill is hours.
        # What was fetched stands if the source now agrees with it; the ledger then differs from the
        # survey, so mta_record_sources leaves the dataset to be surveyed again next run.
        now="$(mta_unit_count "$t" "$id" "$m")"
        if [ "$got" = "$now" ]; then
            warn "$t: $id $m: the source moved from $want to $now rows since the survey; loading the $now fetched"
            break
        fi
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"
        if [ "$got" -lt "$now" ] && [ "$attempt" -lt "$tries" ]; then
            warn "$t: $id $m: staged $got of $now rows, a short response (attempt $attempt); fetching it again"
            continue
        fi
        die "$t: $id $m: staged $got rows, the source counts $want (surveyed) and $now (now), after $attempt attempts"
    done
    if [ "$tc" = - ]; then
        replace_from_staging "$t" "$s"
    else
        have="$(ch_query "SELECT count() FROM \`$DB\`.\`$t\` WHERE toStartOfMonth(\`$tc\`) = toDate('$m')")"
        if [ "$have" != 0 ]; then
            log "$t: replacing the $have rows the table held for $m"
            ch_query "DELETE FROM \`$DB\`.\`$t\` WHERE toStartOfMonth(\`$tc\`) = toDate('$m')" --lightweight_deletes_sync 2
        fi
        append_from_staging "$t" "$s"
    fi
    printf '%s\t%s\t%s\t%s\t%s\n' "$t" "$id" "$m" "$got" "$updated" \
        | ch --query "INSERT INTO \`$DB\`.mta_units (table_name, source_id, month, rows, source_updated_at) FORMAT TSV"
    rm -f "$file"
    log "$t: $id ${m/1970-01-01/(whole)}: $got rows"
}


# --- Turnstiles -----------------------------------------------------------------------------------
# The weekly turnstile files of web.mta.info/developers/turnstile.html, May 2010 to November 2024.
# The MTA has since taken them down - every URL redirects to www.mta.info - and data.ny.gov carries
# only 2014-2022 of them, so they are read from the Internet Archive's captures and mirrored to
# raw/mta/turnstile/; once a file is in the mirror the Wayback Machine is not asked again. Weeks the
# Archive never captured (several in 2023-2024) are missing; the README lists them.
# Until 2014-10-11 a line holds one turnstile and up to eight audits (C/A,UNIT,SCP, then
# DATE,TIME,DESC,ENTRIES,EXITS repeated) with no station name; from 2014-10-18 a line is one audit
# with the station, lines and division.

MTA_TURNSTILE_URL="http://web.mta.info/developers/data/nyct/turnstile"

# mta_turnstile_files: "YYMMDD <capture timestamp> <digest>" for every file the Archive holds a 200
# text/plain capture of. Not simply the latest capture: the Archive also holds truncated ones -
# turnstile_141018.txt was captured whole (2 MB) five times and once as its first megabyte, the
# latest. Every capture, revisits included, votes for its content digest; the digest most captures
# agree on wins (the longest on a tie), and the latest capture of it is the one fetched.
mta_turnstile_files() {
    mta_curl "https://web.archive.org/cdx/search/cdx" --max-time 600 \
        --data-urlencode "url=web.mta.info/developers/data/nyct/turnstile/turnstile_*" \
        --data-urlencode 'output=json' --data-urlencode 'fl=original,timestamp,statuscode,mimetype,length,digest' \
        | python3 -I -c '
import json, re, sys
votes, length, latest = {}, {}, {}
for original, ts, status, mime, size, digest in json.load(sys.stdin)[1:]:
    m = re.search(r"/turnstile_(\d{6})\.txt$", original)
    if not m:
        continue
    k = (m.group(1), digest)
    if status == "200" and mime == "text/plain":
        latest[k] = max(latest.get(k, ""), ts)
        length[k] = max(length.get(k, 0), int(size))
    if (status == "200" and mime == "text/plain") or mime == "warc/revisit":
        votes[k] = votes.get(k, 0) + 1
best = {}
for (f, digest), ts in latest.items():
    score = (votes[(f, digest)], length[(f, digest)])
    if f not in best or score > best[f][0]:
        best[f] = (score, ts, digest)
for f in sorted(best):
    print(f, best[f][1], best[f][2])'
}

mta_turnstile_plan() {
    local out="$1" files
    ch_query "SELECT formatDateTime(month, '%y%m%d') FROM \`$DB\`.mta_units FINAL WHERE table_name = 'mta_subway_turnstiles'" \
        | sort > "$WORK_DIR/turnstiles.loaded"
    files="$(mta_turnstile_files)" || files=
    if [ "$(grep -c . <<<"$files")" -lt 700 ]; then
        # The series ended in 2024, so once it is loaded the Archive has nothing new to say, and
        # its being down must not stop the live tables - which it did from 2026-12-30.
        [ "$(wc -l < "$WORK_DIR/turnstiles.loaded")" -ge 700 ] \
            || die "the Wayback Machine lists only $(grep -c . <<<"$files") turnstile files"
        warn "the Wayback Machine did not list the turnstile files; they are loaded already, going on"
        : > "$out"
        return 0
    fi
    awk -v led="$WORK_DIR/turnstiles.loaded" 'FILENAME == led {done[$1] = 1; next} !($1 in done) {print "turnstile", $1, $2, $3}' \
        "$WORK_DIR/turnstiles.loaded" <(printf '%s\n' "$files") > "$out"
}

# mta_turnstile_fetch <YYMMDD> <capture timestamp> <digest> <file>: from the raw mirror, else from the
# Archive, checked against the capture's digest.
mta_turnstile_fetch() {
    local f="$1" ts="$2" digest="$3" file="$4" key got
    key="$(r2_raw_prefix "turnstile/turnstile_$f.txt")"
    if r2_configured && r2_exists "$key"; then
        fetch "$(r2_public_url "$key")" "$file" && return 0
        warn "the mirror copy of $key could not be used; asking the Wayback Machine"
    fi
    # id_ is the capture byte for byte as it was served - gzip-encoded for the recent ones - and the
    # CDX digest is the base32 SHA-1 of exactly those bytes, so a short read cannot pass.
    mta_curl "https://web.archive.org/web/${ts}id_/$MTA_TURNSTILE_URL/turnstile_$f.txt" --max-time 3600 -L -o "$file.raw"
    got="$(python3 -I -c 'import base64, hashlib, sys; print(base64.b32encode(hashlib.sha1(open(sys.argv[1], "rb").read()).digest()).decode())' "$file.raw")"
    [ "$got" = "$digest" ] || die "turnstile_$f: the capture of $ts has digest $got, the Archive lists $digest"
    if [ "$(head -c 2 "$file.raw" | od -An -tx1 | tr -d ' \n')" = 1f8b ]; then
        gzip -dc "$file.raw" > "$file"
        rm -f "$file.raw"
    else
        mv "$file.raw" "$file"
    fi
    # Not the first line: turnstile_120714.txt as the MTA published it opens with ten lines of junk.
    local lines good
    lines="$(grep -c '[^[:space:]]' "$file" || true)"
    good="$(grep -cE '^(C/A,UNIT|[A-Z0-9]+,R[0-9]+,)' "$file" || true)"
    [ "${lines:-0}" -gt 0 ] && [ $((good * 100)) -ge $((lines * 99)) ] \
        || die "turnstile_$f: the capture of $ts is not a turnstile file ($good of $lines lines look like one): $(head -c 120 "$file" | tr -cd '[:print:]')"
    r2_upload "$file" "$key"
}

# mta_turnstile_load <YYMMDD> <capture timestamp> <digest>
mta_turnstile_load() {
    local f="$1" ts="$2" digest="$3" d s file want bad got have
    d="20${f:0:2}-${f:2:2}-${f:4:2}"
    s="mta_subway_turnstiles_u_$f"
    file="$WORK_DIR/turnstile_$f.txt"
    mta_turnstile_fetch "$f" "$ts" "$digest" "$file"
    # Every record is parsed and checked, and only well-formed audits are kept. Two kinds are dropped:
    # cut-off records, shorter than an audit - 5,503 lines of 120428 (unit R521, door alarms) stop before
    # their last audit's exits register, and 141206's last line ends mid-word - and complete records
    # that do not parse, like the junk lines heading 120714 or an empty register. Both are logged. More
    # than one in a thousand of the second kind fails the file: that would be a format this loader
    # does not understand rather than a stray record.
    local records
    if head -5 "$file" | grep -q '^C/A,UNIT'; then
        records="SELECT trim(f[1]) AS control_area, trim(f[2]) AS unit, trim(f[3]) AS scp, trim(f[4]) AS station,
                        trim(f[5]) AS line_name, trim(f[6]) AS division,
                        parseDateTimeOrNull(trim(f[7]) || ' ' || trim(f[8]), '%m/%d/%Y %H:%i:%s', 'America/New_York') AS t,
                        trim(f[9]) AS description, trim(f[10]) AS e, trim(f[11]) AS x,
                        length(f) = 11 AND match(trim(f[2]), '^R[0-9]+\$') AND t IS NOT NULL
                            AND match(e, '^-?[0-9]+\$') AND match(x, '^-?[0-9]+\$') AS ok,
                        length(f) < 11 AS cut
                 FROM (SELECT splitByChar(',', replaceAll(line, '\r', '')) AS f FROM file('$file', LineAsString)
                       WHERE trim(line) != '' AND NOT startsWith(line, 'C/A,UNIT'))"
    else
        # Each audit is five fields after the first three; a line may carry fewer than eight, and a
        # trailing group of fewer than five fields is a cut-off audit.
        records="SELECT trim(f[1]) AS control_area, trim(f[2]) AS unit, trim(f[3]) AS scp, '' AS station, '' AS line_name, '' AS division,
                        parseDateTimeOrNull(trim(a[1]) || ' ' || trim(a[2]), '%m-%d-%y %H:%i:%s', 'America/New_York') AS t,
                        trim(a[3]) AS description, trim(a[4]) AS e, trim(a[5]) AS x,
                        length(a) = 5 AND match(trim(f[2]), '^R[0-9]+\$') AND t IS NOT NULL
                            AND match(e, '^-?[0-9]+\$') AND match(x, '^-?[0-9]+\$') AS ok,
                        length(a) < 5 AS cut
                 FROM (SELECT splitByChar(',', replaceAll(line, '\r', '')) AS f FROM file('$file', LineAsString) WHERE trim(line) != '')
                 ARRAY JOIN arrayFilter(x -> x[1] != '', arrayMap(i -> arraySlice(f, 4 + 5 * i, 5), range(intDiv(length(f) + 1, 5)))) AS a"
    fi
    local cut
    read -r want cut bad < <(ch_local --query "SELECT countIf(ok), countIf(NOT ok AND cut), countIf(NOT ok AND NOT cut) FROM ($records)" --output-format TSV)
    [ "${cut:-0}" = 0 ] || warn "turnstile_$f: dropped $cut cut-off record(s)"
    if [ "${bad:-0}" != 0 ]; then
        [ $((bad * 1000)) -le $((want + bad)) ] || die "turnstile_$f: $bad of $((want + bad)) complete records do not parse"
        warn "turnstile_$f: dropped $bad complete record(s) that do not parse, of $((want + bad))"
    fi
    s="$(create_staging mta_subway_turnstiles "$s")"
    ch_insert_local "$s" "SELECT control_area, unit, scp, station, line_name, division, assumeNotNull(t) AS time, description,
                                 toInt64(e) AS entries, toInt64(x) AS exits, toDate('$d') AS file_date
                          FROM ($records) WHERE ok" \
        || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"; die "turnstile_$f: insert failed"; }
    got="$(table_rows "$s")"
    [ "$got" = "$want" ] || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"; die "turnstile_$f: staged $got audits, the file has $want well-formed"; }
    have="$(ch_query "SELECT count() FROM \`$DB\`.mta_subway_turnstiles WHERE file_date = '$d'")"
    if [ "$have" != 0 ]; then
        log "turnstile_$f: replacing the $have rows the table held"
        ch_query "DELETE FROM \`$DB\`.mta_subway_turnstiles WHERE file_date = '$d'" --lightweight_deletes_sync 2
    fi
    append_from_staging mta_subway_turnstiles "$s"
    # source_updated_at records the capture used.
    printf 'mta_subway_turnstiles\tweb.mta.info\t%s\t%s\t%s\n' "$d" "$got" "$(date -u -d "${ts:0:8} ${ts:8:2}:${ts:10:2}:${ts:12:2}" +%s)" \
        | ch --query "INSERT INTO \`$DB\`.mta_units (table_name, source_id, month, rows, source_updated_at) FORMAT TSV"
    rm -f "$file"
    log "turnstile_$f: $got audits"
}
