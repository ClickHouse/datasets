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
#   * BigQuery (measurement-lab.ndt.*), which is the route M-Lab recommends. Reaching it needs
#     roles/bigquery.user on our own project, the same grant CrUX is waiting on - see
#     docs/bigquery-credentials.md - and then also whatever M-Lab grants on their datasets, which
#     a service account here cannot currently even list.
#   * The public GCS archive, as millions of small .tgz of gzipped JSON - one day of ndt7 alone is
#     over a thousand tarballs and ~2 GB, and the series runs to 2009.
#
# The statistics are M-Lab's own aggregation of exactly that data, they are open, and they answer
# most of what the raw tests are asked for.

MLAB_BUCKET="${MLAB_BUCKET:-statistics-mlab-oti}"
MLAB_BUCKET_HTTP="${MLAB_BUCKET_HTTP:-https://storage.googleapis.com/$MLAB_BUCKET}"
MLAB_JOBS="${MLAB_JOBS:-8}"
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
MLAB_SCOPES="${MLAB_SCOPES:-continent country region asn continent_asn country_asn region_asn city city_asn}"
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

# mlab_scope_of <key> - "<scope> <scope_id> <year>" for an object path.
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
        printf 'asn %s %s\n' "${p[2]}" "$year"; return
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
        *) base=city;      id="${p[3]}/${p[4]}" ;;
    esac
    if [ "$asn_at" -gt 0 ]; then
        printf '%s_asn %s/%s %s\n' "$base" "$id" "${p[$(( asn_at + 1 ))]}" "$year"
    else
        printf '%s %s %s\n' "$base" "$id" "$year"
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

# mlab_load_unit <key>
#
# The file is one JSON array, so it is read as a single string and exploded with arrayJoin - the
# alternative, inferring a schema, would differ between a 2020 file and a 2024 one. Every output
# column is aliased to its target name: ch_insert_local moves rows as FORMAT Native, which matches
# by *name*, and an unaliased expression matches nothing while exiting zero.
mlab_load_unit() {
    local key="$1"
    local scope scope_id year
    read -r scope scope_id year < <(mlab_scope_of "$key")
    local f="$WORK_DIR/$(echo "$key" | tr / _)"
    "${MLAB_CURL[@]}" "$MLAB_BUCKET_HTTP/$key" -o "$f" 2>/dev/null \
        || { warn "$key: not fetched"; return 1; }

    local qid; qid="mlab-$(echo "$key" | tr -c 'a-zA-Z0-9' '-')"
    if ! INSERT_QUERY_ID="$qid" ch_insert_local mlab_daily_stats "
        SELECT '$scope' AS scope, '$scope_id' AS scope_id,
               toDate(JSONExtractString(r, 'date')) AS date,
               toFloat32(JSONExtractFloat(r, 'bucket_min')) AS bucket_min,
               toFloat32(JSONExtractFloat(r, 'bucket_max')) AS bucket_max,
               toUInt32(JSONExtractUInt(r, 'asn')) AS asn,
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
        FROM (SELECT arrayJoin(JSONExtractArrayRaw(line)) AS r FROM file('$f', LineAsString))
        WHERE JSONExtractString(r, 'date') != ''"; then
        warn "$key: insert failed"; drop_parts_of mlab_daily_stats "$qid"; rm -f "$f"; return 1
    fi
    local rows; rows="$(inserted_rows "$qid")"
    ch_query "INSERT INTO \`$DB\`.mlab_files (key, scope, scope_id, year, rows_loaded)
              VALUES ('$key', '$scope', '$scope_id', $year, $rows)" >/dev/null
    rm -f "$f"
    log "$scope $scope_id $year: $(printf "%'d" "$rows") rows"
}
