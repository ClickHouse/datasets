# JPL's Small-Body Database, through the SSD query API:
# https://ssd-api.jpl.nasa.gov/doc/sbdb_query.html
#
# JPL's fair use policy is short and binding: one request at a time (no concurrency), an
# application-specific User-Agent with contact details, cache rather than re-request, and back off
# on errors instead of retrying into a wall. Everything here is serial for that reason - the whole
# catalog is eight requests, so there is nothing to gain by being rude about it.
#
# The API answers with columns and rows rather than objects: {"fields":[...],"data":[[...],...]}.
# Every value arrives as a JSON string or null regardless of its type, so the cast happens here and
# an empty string has to mean "not measured" rather than zero.

SBDB_API="https://ssd-api.jpl.nasa.gov/sbdb_query.api"
SBDB_UA="ClickHouse-datasets/1.0 (+https://github.com/ClickHouse/datasets; milovidov@clickhouse.com)"
SBDB_FIELDS="spkid,full_name,pdes,name,prefix,kind,neo,pha,class,H,G,diameter,albedo,rot_per,epoch,e,a,q,i,om,w,ma,n,per,moid,moid_jup,t_jup,first_obs,last_obs,n_obs_used,producer"
# 200,000 rows is about 50 MB and eight seconds. Larger pages work but make a failure expensive to
# redo, and the point is to ask for the catalog once, not to ask for it fast.
SBDB_PAGE="${SBDB_PAGE:-200000}"

# sbdb_get <url> <destination> - one request, serial, polite, and loud when it fails.
sbdb_get() {
    local url="$1" dest="$2" code
    code="$(curl -sS --max-time 900 -A "$SBDB_UA" -o "$dest" -w '%{http_code}' "$url" || echo 000)"
    [ "$code" = 200 ] || die "$url returned HTTP $code (fair use policy: back off, do not retry in a loop)"
    # The API reports its own errors inside a 200, so a bare HTTP check is not enough.
    grep -q '"data"' "$dest" || die "$url returned no data block: $(head -c 300 "$dest")"
}

# sbdb_count -> how many bodies the catalog holds right now
sbdb_count() {
    local f="$WORK_DIR/count.json"
    sbdb_get "$SBDB_API?fields=spkid&limit=1" "$f"
    python3 -c "import json;print(json.load(open('$f'))['count'])"
}

# sbdb_select <file> - the cast from the API's all-strings rows to the table's types.
# Booleans arrive as 'Y'/'N'/null, dates as 'YYYY-MM-DD' or empty, and numbers as strings that are
# empty when nobody has measured the quantity. toFloat32OrZero would turn those into 0, which for a
# diameter or an albedo reads as a measurement of zero - so the five measured quantities are the
# table's only Nullable columns and come through as NULL.
sbdb_select() {
    cat <<SQL
SELECT
    toUInt32(c[1]) AS spkid,
    trim(BOTH ' ' FROM c[2]) AS full_name,
    c[3] AS pdes, c[4] AS name, c[5] AS prefix, c[6] AS kind,
    c[7] = 'Y' AS neo, c[8] = 'Y' AS pha, c[9] AS class,
    toFloat32OrNull(c[10]) AS h, toFloat32OrNull(c[11]) AS g,
    toFloat32OrNull(c[12]) AS diameter, toFloat32OrNull(c[13]) AS albedo,
    toFloat32OrNull(c[14]) AS rot_per,
    toFloat64OrZero(c[15]) AS epoch,
    toFloat64OrZero(c[16]) AS e, toFloat64OrZero(c[17]) AS a, toFloat64OrZero(c[18]) AS q,
    toFloat64OrZero(c[19]) AS i, toFloat64OrZero(c[20]) AS om, toFloat64OrZero(c[21]) AS w,
    toFloat64OrZero(c[22]) AS ma, toFloat64OrZero(c[23]) AS n, toFloat64OrZero(c[24]) AS per,
    toFloat64OrZero(c[25]) AS moid, toFloat64OrZero(c[26]) AS moid_jup, toFloat64OrZero(c[27]) AS t_jup,
    toDate32OrDefault(c[28], toDate32('1970-01-01')) AS first_obs,
    toDate32OrDefault(c[29], toDate32('1970-01-01')) AS last_obs,
    toUInt32OrZero(c[30]) AS n_obs_used,
    c[31] AS producer,
    now() AS retrieved_at
FROM (
    SELECT arrayMap(x -> ifNull(x, ''), JSONExtract(row, 'Array(Nullable(String))')) AS c
    FROM file('$1', LineAsString, 'row String')
)
WHERE length(c) = 31 AND c[1] != ''
SQL
}

# sbdb_load <table>
# Paged, serial, into a staging table and swapped at the end: the catalog grows by thousands of new
# designations a week and orbits are refitted constantly, so it is replaced rather than appended.
sbdb_load() {
    cd "$WORK_DIR"
    local t="$1" total from=0 f page=0 s
    total="$(sbdb_count)"
    log "the catalog holds $total small bodies"
    s="$(create_staging "$t")"
    while [ "$from" -lt "$total" ]; do
        page=$((page + 1)); f="sbdb-$page.json"
        sbdb_get "$SBDB_API?fields=$SBDB_FIELDS&limit=$SBDB_PAGE&limit-from=$from" "$f"
        # The rows are a JSON array of arrays inside the response; split it into one line per row so
        # that clickhouse-local reads 200,000 small values instead of one 50 MB one.
        python3 -c "
import json, sys
d = json.load(open('$f'))
with open('$f.rows', 'w') as out:
    for r in d['data']:
        out.write(json.dumps(r) + '\n')
print(len(d['data']))" > "$f.n"
        ch_insert_local "$s" "$(sbdb_select "$f.rows")"
        rm -f "$f" "$f.rows"
        from=$((from + SBDB_PAGE))
        log "page $page: $(cat "$f.n") bodies read, $(ch_query "SELECT count() FROM \`$DB\`.\`$s\`") loaded"
        rm -f "$f.n"
    done
    replace_from_staging "$t" "$s"
}
