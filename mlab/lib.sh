# Measurement Lab's published daily statistics.
#
#   https://storage.googleapis.com/statistics-mlab-oti/v0/<scope path>/<year>/histogram_daily_stats.json
#
#     v0/<CC>/<year>/                      continent      ('AF', 'NA', ...)
#     v0/<CC>/<country>/<year>/            country
#     v0/<CC>/<country>/<region>/<year>/   region         (ISO 3166-2, 'US-AK')
#     v0/asn/<asn>/<year>/                 autonomous system
#
# Anonymous, no credentials, one object per scope per year. The bucket holds only this one file
# name, so enumerating it is one paginated listing of the whole bucket - which is cached, because
# it is tens of thousands of objects and it does not change between runs now that M-Lab's
# statistics pipeline has stopped publishing (the last date in the data is 2024-03-26).
#
# What is NOT here is the raw NDT tests - billions of them since 2009. They exist in two places and
# neither is loadable as things stand:
#
#   * BigQuery (measurement-lab.ndt.*), which is the route M-Lab recommends. Creating jobs is no
#     longer the problem - roles/bigquery.jobUser landed on 2026-10-16, see
#     docs/bigquery-credentials.md, and chrome-ux-report reads fine with it - but
#     measurement-lab:ndt.unified_downloads still answers "User does not have permission to query
#     table". That grant is M-Lab's to make, not ours.
#   * The public GCS archive, as millions of small .tgz of gzipped JSON - one day of ndt7 alone is
#     over a thousand tarballs and ~2 GB, and the series runs to 2009.
#
# The statistics are M-Lab's own aggregation of exactly that data, they are open, and they answer
# most of what the raw tests are asked for.

MLAB_BUCKET="${MLAB_BUCKET:-statistics-mlab-oti}"
MLAB_BUCKET_HTTP="${MLAB_BUCKET_HTTP:-https://storage.googleapis.com/$MLAB_BUCKET}"
MLAB_JOBS="${MLAB_JOBS:-4}"
# Objects per batch, and connections per batch. Four batches of 500 with sixteen connections each
# is 64 in flight against a Google Cloud Storage bucket, which is nothing to it - the old setting
# was eight objects at a time because each one was its own process, insert and query_log lookup.
MLAB_BATCH="${MLAB_BATCH:-500}"
MLAB_FETCH="${MLAB_FETCH:-16}"
# Which aggregations to load, coarsest first. The bucket is 8.19 million objects and they are not
# evenly distributed:
#
#   continent 35   country 1,229   region 16,198   asn 259,057
#   continent_asn 271,851   country_asn 300,570   region_asn 491,509
#   city 980,157   city_asn 5,873,695
#
# The four coarse scopes are 276,519 objects and answer nearly every question of this data; city x
# AS is 72% of the bucket, for slices that are often a handful of tests. All of it is loaded, in
# that order, so that an interrupted backfill has the useful part of it.
MLAB_SCOPES="${MLAB_SCOPES:-continent country region asn continent_asn country_asn region_asn city city_asn county county_asn}"
MLAB_CURL=(curl -sS --fail --retry 5 --retry-delay 3 --max-time 600 -L)

# mlab_keys - every object in the bucket, cached for a week.
mlab_keys() {
    local f="$STATE_DIR/keys.txt"
    if [ -s "$f" ] && [ "$(( $(date +%s) - $(stat -c %Y "$f") ))" -lt 604800 ]; then
        cat "$f"; return 0
    fi
    log "listing the statistics bucket (tens of thousands of objects)"
    python3 - "$MLAB_BUCKET" > "$f.tmp" <<'PY'
import json, sys, urllib.request
bucket = sys.argv[1]
base = (f"https://storage.googleapis.com/storage/v1/b/{bucket}/o"
        "?maxResults=1000&fields=items(name),nextPageToken&prefix=v0/")
token = None
while True:
    url = base + (f"&pageToken={token}" if token else "")
    for attempt in range(5):
        try:
            data = json.load(urllib.request.urlopen(url, timeout=120))
            break
        except Exception as e:
            if attempt == 4:
                raise
    for item in data.get("items", []):
        print(item["name"])
    token = data.get("nextPageToken")
    if not token:
        break
PY
    mv "$f.tmp" "$f"
    cat "$f"
}

# mlab_scope_of <key> - "<scope>\t<scope_id>\t<year>" for an object path.
#
# Tab separated, and read back with IFS=$'\t'. A city scope id is "AO-LUA/Kilamba Kiaxi" and a
# city_asn one is "AO-LUA/Kilamba Kiaxi/36907": splitting those on whitespace gives a scope id of
# "AO-LUA/Kilamba" and a year of "Kiaxi/36907", and the year is a UInt16.
#
# The bucket is a full cross product, which is not obvious from the documentation and is most of
# its two million objects:
#
#   v0/NA/2021/                        continent       NA
#   v0/NA/US/2021/                     country         US
#   v0/NA/US/US-AK/2021/               region          US-AK
#   v0/NA/US/US-AK/Juneau/2021/        city            US-AK/Juneau
#   v0/asn/13335/2021/                 asn             13335
#   v0/NA/US/asn/13335/2021/           country_asn     US/13335
#   v0/NA/US/US-AK/asn/13335/2021/     region_asn      US-AK/13335
#   v0/NA/US/US-AK/Juneau/asn/13335/   city_asn        US-AK/Juneau/13335
#
# The cross-product slices are two thirds of the objects and are mostly tiny sample counts - a
# single ISP in a single town - so they are loaded last. MLAB_SCOPES narrows the set.
mlab_scope_of() {
    local key="$1"
    local -a p
    IFS='/' read -r -a p <<<"$key"
    local n=${#p[@]}
    local year="${p[$(( n - 2 ))]}"
    local asn_at=-1 i
    for (( i = 1; i < n - 2; i++ )); do
        [ "${p[$i]}" = asn ] && { asn_at=$i; break; }
    done
    if [ "$asn_at" = 1 ]; then
        printf 'asn\t%s\t%s\n' "${p[2]}" "$year"; return
    fi
    # Geographic components, skipping the leading 'v0' and the continent code, which is implied by
    # the country and would make every id ambiguous between 'NA/US' and 'US'.
    # The geographic components run from index 1 up to the year, or up to 'asn' if this is a
    # cross-product path. The continent is dropped from the id: it is implied by the country, and
    # keeping it would make 'NA/US' and 'US' two names for the same thing.
    local gend=$(( asn_at > 0 ? asn_at : n - 2 ))
    local gcount=$(( gend - 1 ))
    local base id
    case "$gcount" in
        1) base=continent; id="${p[1]}" ;;
        2) base=country;   id="${p[2]}" ;;
        3) base=region;    id="${p[3]}" ;;
        *)
            # A US county is not a city. M-Lab publishes county aggregates at
            # v0/NA/US/counties/<FIPS>/..., which has the same component count as a city path
            # and was being labelled `city` with a scope id of `counties/01001` - 34 million
            # rows claiming to be cities of a region called "counties".
            if [ "${p[3]}" = counties ]; then
                base=county; id="${p[4]}"
            else
                # Every component from the city onwards, not just the first. A city name can
                # contain a slash - `Areias/Barro` in Pernambuco - and taking p[4] alone
                # truncated the id to `BR-PE/Areias`, which is a different place and collides
                # with the real Areias. 230 million rows disagreed with their own city column.
                local rest; rest="$(IFS=/; echo "${p[*]:4:$(( gend - 4 ))}")"
                base=city; id="${p[3]}/$rest"
            fi
            ;;
    esac
    if [ "$asn_at" -gt 0 ]; then
        printf '%s_asn\t%s/%s\t%s\n' "$base" "$id" "${p[$(( asn_at + 1 ))]}" "$year"
    else
        printf '%s\t%s\t%s\n' "$base" "$id" "$year"
    fi
}

# mlab_asn_of <key> - the AS number in a cross-product path, or 0.
mlab_asn_of() {
    local key="$1"
    local -a p
    IFS='/' read -r -a p <<<"$key"
    local i
    for (( i = 1; i < ${#p[@]} - 2; i++ )); do
        [ "${p[$i]}" = asn ] && { echo "${p[$(( i + 1 ))]}"; return; }
    done
    echo 0
}

# Each object is one JSON array, so it is read as a single string and exploded with arrayJoin -
# the alternative, inferring a schema, would differ between a 2020 file and a 2024 one.

# The fields of a statistics row, as they come out of the JSON. Shared by the data insert and the
# per-key count below so that the two cannot drift: the ledger is only a check on the table if
# both sides count the same rows.
MLAB_ROW_FILTER="JSONExtractString(r, 'date') != ''"

# mlab_load_batch <file of keys>
# Loads every key named in the file in one pass: one parallel fetch, one INSERT into the data
# table, one INSERT into the ledger. Nothing is per-object except the GET.
#
# It used to be one object per invocation, and that is why this exists. Each object costs about
# 0.9 s of ClickHouse - a clickhouse-local start, the insert, a SYSTEM FLUSH LOGS and a query_log
# lookup to find out how many rows went in, and a one-row ledger insert - against 0.16 s to fetch
# it. Measured on this machine under load that came to 1.75 objects a second across eight workers,
# and the bucket holds 8.19 million of them: fifty-four days. Batched, the fixed cost is paid once
# per few hundred objects and the fetch becomes the limit, which is where it belongs.
#
# The per-key row count no longer comes from written_rows, because asking query_log once per
# object was a third of the cost. It is a second, much cheaper pass over the same local files -
# the JSON array is split but its forty fields are not - and it is still an independent check on
# the table: if the insert silently dropped rows, the ledger total would not match.
mlab_load_batch() {
    local list="$1" dir map cfg n=0 fetched qid
    dir="$WORK_DIR/batch-$BASHPID"; rm -rf "$dir"; mkdir -p "$dir"
    map="$dir/map.tsv"; cfg="$dir/urls.conf"

    # Skip what the ledger already has. The runner filters the whole todo list before splitting it
    # into batches, so this should normally find nothing - but a loader that silently doubles its
    # data when the same batch is handed to it twice is a trap, and this costs one query. The
    # keys go in the query rather than being read from the file by the server, which cannot see
    # the working directory, and single quotes are doubled because a city can be N'Djamena.
    local have="$dir/have.txt"
    ch_query "SELECT key FROM \`$DB\`.mlab_files FINAL WHERE key IN ($(
        awk '{ gsub(/\x27/, "\x27\x27"); printf "%s\x27%s\x27", (NR > 1 ? "," : ""), $0 }' "$list"
    ))" 2>/dev/null | sort > "$have" || : > "$have"

    # Files are numbered, not named after the key. A city scope id is "US/Chicago" and a city name
    # is whatever the geolocation database says it is, so encoding one in a file name needs an
    # escaping scheme and a way to undo it in SQL. An index and a side-car TSV need neither.
    : > "$map.all"
    local key scope scope_id year idx
    while read -r key; do
        [ -n "$key" ] || continue
        n=$((n + 1)); printf -v idx '%06d' "$n"
        IFS=$'\t' read -r scope scope_id year < <(mlab_scope_of "$key")
        # The AS number comes from the path as well as the JSON. For continent_asn objects the
        # JSON carries no `asn` field at all, so the column was 0 for 34 million rows whose
        # scope id ends in the very number that is missing from them.
        printf '%s\t%s\t%s\t%s\t%s\t%s\n' \
            "$idx" "$key" "$scope" "$scope_id" "$year" "$(mlab_asn_of "$key")" >> "$map.all"
    done < <(comm -23 <(sort -u "$list") "$have")

    # One curl, many connections. A batch of several hundred objects fetched one at a time is
    # 0.16 s each and dwarfs everything else; --parallel multiplexes them over a handful of
    # connections to the same host, which is both faster and gentler than a process per object.
    #
    # The config is written by python because the keys need percent-encoding: 1,039,680 of the
    # 8.19 million carry a space or an accent, because a key contains a city name as the
    # geolocation database spells it - "AO-LUA/Kilamba Kiaxi" - and curl sends what it is given.
    python3 -c "
import sys, urllib.parse
base, d = sys.argv[1], sys.argv[2]
with open(sys.argv[3]) as m, open(sys.argv[4], 'w') as cfg:
    for line in m:
        idx, key = line.split('\t')[:2]
        cfg.write('url = \"%s/%s\"\noutput = \"%s/%s.json\"\n'
                  % (base, urllib.parse.quote(key, safe='/'), d, idx))
" "$MLAB_BUCKET_HTTP" "$dir" "$map.all" "$cfg"

    curl -sS --fail --remove-on-error --retry 5 --retry-delay 3 --max-time 600 -L \
         --parallel --parallel-max "$MLAB_FETCH" -K "$cfg" 2>/dev/null || true

    # Whatever did not arrive is simply left out of the map, so it is absent from the ledger too
    # and the next run picks it up again. A 404 here is normal: the listing is cached for a week.
    awk -F'\t' -v d="$dir" '{ f = d "/" $1 ".json"; if ((getline line < f) > 0) print; close(f) }' \
        "$map.all" > "$map"
    fetched="$(wc -l < "$map")"
    [ "$fetched" -gt 0 ] || { rm -rf "$dir"; return 0; }

    qid="mlab-batch-$(basename "$list")-$(date -u +%s)"
    if ! INSERT_QUERY_ID="$qid" ch_insert_local mlab_daily_stats "$(mlab_select "$dir")"; then
        warn "$(basename "$list"): insert failed"
        drop_parts_of mlab_daily_stats "$qid"
        rm -rf "$dir"; return 1
    fi
    # Only now, and only for the keys whose rows are in: a ledger row is a promise that the data
    # table holds that object, so it is written after the insert has returned and never before.
    if ! ch_insert_local mlab_files "$(mlab_ledger_select "$dir")"; then
        warn "$(basename "$list"): ledger insert failed, $fetched object(s) will be loaded again"
        drop_parts_of mlab_daily_stats "$qid"
        rm -rf "$dir"; return 1
    fi
    rm -rf "$dir"
    log "$(basename "$list"): $fetched object(s)"
}

# mlab_join <dir> - the join every statement below starts from: each JSON row beside the scope,
# scope id and year of the object it came from, which exist only in that object's path.
mlab_join() {
    cat <<SQL
FROM (
    SELECT splitByChar('.', _file)[1] AS idx, arrayJoin(JSONExtractArrayRaw(line)) AS r
    FROM file('$1/*.json', LineAsString)
) AS d
INNER JOIN (
    SELECT * FROM file('$1/map.tsv', TSV,
                       'idx String, key String, scope String, scope_id String, year UInt16,
                        asn_path UInt32')
) AS m USING (idx)
WHERE $MLAB_ROW_FILTER
SQL
}

# mlab_ledger_select <dir> - one row per object, counting exactly the rows the data insert took.
mlab_ledger_select() {
    cat <<SQL
SELECT any(m.key) AS key, any(m.scope) AS scope, any(m.scope_id) AS scope_id,
       any(m.year) AS year, count() AS rows_loaded
$(mlab_join "$1")
GROUP BY idx
SQL
}

# mlab_select <dir>
# Every output column is aliased to its target name: ch_insert_local moves rows as FORMAT Native,
# which matches by *name*, and an unaliased expression matches nothing and inserts silently.
mlab_select() {
    cat <<SQL
SELECT m.scope AS scope, m.scope_id AS scope_id,
       toDate(JSONExtractString(r, 'date')) AS date,
       toFloat32(JSONExtractFloat(r, 'bucket_min')) AS bucket_min,
       toFloat32(JSONExtractFloat(r, 'bucket_max')) AS bucket_max,
       if(JSONExtractUInt(r, 'asn') != 0, toUInt32(JSONExtractUInt(r, 'asn')), m.asn_path) AS asn,
       JSONExtractString(r, 'continent_code') AS continent_code,
       JSONExtractString(r, 'country_code') AS country_code,
       JSONExtractString(r, 'ISO3166_2region1') AS region_code,
       JSONExtractString(r, 'city') AS city,
       toFloat32(JSONExtractFloat(r, 'download_MIN')) AS download_MIN,
       toFloat32(JSONExtractFloat(r, 'download_Q25')) AS download_Q25,
       toFloat32(JSONExtractFloat(r, 'download_MED')) AS download_MED,
       toFloat32(JSONExtractFloat(r, 'download_AVG')) AS download_AVG,
       toFloat32(JSONExtractFloat(r, 'download_Q75')) AS download_Q75,
       toFloat32(JSONExtractFloat(r, 'download_MAX')) AS download_MAX,
       toFloat32(JSONExtractFloat(r, 'download_minRTT_MED')) AS download_minRTT_MED,
       toFloat32(JSONExtractFloat(r, 'upload_MIN')) AS upload_MIN,
       toFloat32(JSONExtractFloat(r, 'upload_Q25')) AS upload_Q25,
       toFloat32(JSONExtractFloat(r, 'upload_MED')) AS upload_MED,
       toFloat32(JSONExtractFloat(r, 'upload_AVG')) AS upload_AVG,
       toFloat32(JSONExtractFloat(r, 'upload_Q75')) AS upload_Q75,
       toFloat32(JSONExtractFloat(r, 'upload_MAX')) AS upload_MAX,
       toFloat32(JSONExtractFloat(r, 'upload_minRTT_MED')) AS upload_minRTT_MED,
       toUInt32(JSONExtractUInt(r, 'dl_samples_bucket')) AS dl_samples_bucket,
       toUInt32(JSONExtractUInt(r, 'dl_samples_day')) AS dl_samples_day,
       toFloat32(JSONExtractFloat(r, 'dl_frac_bucket')) AS dl_frac_bucket,
       toFloat32(JSONExtractFloat(r, 'dl_LOG_AVG_rnd1')) AS dl_LOG_AVG_rnd1,
       toFloat32(JSONExtractFloat(r, 'dl_LOG_AVG_rnd2')) AS dl_LOG_AVG_rnd2,
       toFloat32(JSONExtractFloat(r, 'dl_minRTT_LOG_AVG_rnd1')) AS dl_minRTT_LOG_AVG_rnd1,
       toFloat32(JSONExtractFloat(r, 'dl_minRTT_LOG_AVG_rnd2')) AS dl_minRTT_LOG_AVG_rnd2,
       toUInt32(JSONExtractUInt(r, 'ul_samples_bucket')) AS ul_samples_bucket,
       toUInt32(JSONExtractUInt(r, 'ul_samples_day')) AS ul_samples_day,
       toFloat32(JSONExtractFloat(r, 'ul_frac_bucket')) AS ul_frac_bucket,
       toFloat32(JSONExtractFloat(r, 'ul_LOG_AVG_rnd1')) AS ul_LOG_AVG_rnd1,
       toFloat32(JSONExtractFloat(r, 'ul_LOG_AVG_rnd2')) AS ul_LOG_AVG_rnd2,
       toFloat32(JSONExtractFloat(r, 'ul_minRTT_LOG_AVG_rnd1')) AS ul_minRTT_LOG_AVG_rnd1,
       toFloat32(JSONExtractFloat(r, 'ul_minRTT_LOG_AVG_rnd2')) AS ul_minRTT_LOG_AVG_rnd2
$(mlab_join "$1")
SQL
}
