# The RUM Archive (https://rumarchive.com), read out of BigQuery by exporting to GCS first.
#
# Not through the bigquery() table function. Measured on this machine, that reads the Akamai
# page-loads table at 815 rows/s, which is 25 days for that one table and about 44 days for the
# six - see docs/bigquery-table-function-throughput.md for why (row-oriented JSON over sequential
# REST pagination). `bq extract` writes Parquet instead, runs server-side in seconds, and costs
# nothing: one day-partition exported in 6 s and read back at a rate that makes the whole archive
# a day's work rather than a month's.
#
# Everything here is CC BY-SA 4.0, so it can be republished with attribution. See the README.

# Credentials and the staging bucket come from config.env; see docs/bigquery-credentials.md.
RUM_GCP_PROJECT="${RUM_GCP_PROJECT:-${BQ_BILLING_PROJECT:-}}"
RUM_BUCKET="${RUM_BUCKET:-gs://${GCS_STAGING_BUCKET:-}}"
RUM_BUCKET_HTTP="${RUM_BUCKET_HTTP:-https://storage.googleapis.com/${GCS_STAGING_BUCKET:-}}"
export PATH="$PATH:$REPO_ROOT/google-cloud-sdk/bin"

# feed | bigquery project | bigquery table | target ClickHouse table
# Five of the six upstream tables are different aggregations of page-load beacons and stack into
# one table; resources is its own shape. cloudflare_asn is listed and is currently empty, which
# costs one metadata call a run and means it starts loading by itself the day it is populated.
RUM_FEEDS="${RUM_FEEDS:-\
akamai:akamai-mpulse-rumarchive:rumarchive_page_loads:rum_archive_page_loads \
akamai_individual:akamai-mpulse-rumarchive:rumarchive_page_loads_individual:rum_archive_page_loads \
cloudflare:cf-open-web-performance:rumarchive_page_loads:rum_archive_page_loads \
cloudflare_user_agent:cf-open-web-performance:rumarchive_user_agent:rum_archive_page_loads \
cloudflare_asn:cf-open-web-performance:rumarchive_asn:rum_archive_page_loads \
akamai_resources:akamai-mpulse-rumarchive:rumarchive_resources:rum_archive_resources}"

# rum_partitions <project> <table> - the day-partitions that exist, oldest first, with row counts.
#
# Through the bq CLI, which authenticates as the logged-in gcloud user rather than as the service
# account. That split is deliberate and not avoidable here: the service account can read public
# table *data* (tabledata.list needs no job, and public datasets grant read to any authenticated
# principal) but it has no bigquery.jobs.create in this project, so it cannot run a query or an
# extract. Listing partitions reads INFORMATION_SCHEMA, which is a query. So ClickHouse uses the
# key and this script uses gcloud; granting the service account roles/bigquery.user would let both
# use the key, and needs project IAM rights nobody here has.
#
# INFORMATION_SCHEMA.PARTITIONS is metadata: it scans none of the table's bytes and costs nothing.
rum_partitions() {
    local proj="$1" tbl="$2"
    bq --project_id="$RUM_GCP_PROJECT" query --nouse_legacy_sql --format=csv --max_rows=100000 \
        "SELECT partition_id, total_rows FROM \`$proj.rumarchive.INFORMATION_SCHEMA.PARTITIONS\`
         WHERE table_name = '$tbl' AND partition_id != '__NULL__' ORDER BY partition_id" 2>/dev/null \
    | tail -n +2 | tr ',' ' '
}

# rum_load_day <feed> <project> <bq table> <target> <YYYYMMDD> <expected rows>
# Export one day-partition to GCS as Parquet, read it in, record it, delete the staging copy.
rum_load_day() {
    local feed="$1" proj="$2" tbl="$3" target="$4" day="$5" bq_rows="${6:-0}"
    local gs="$RUM_BUCKET/rum/$feed/$day" url="$RUM_BUCKET_HTTP/rum/$feed/$day/*.parquet"
    local qid="rum-$feed-$day" cols lower upper rows bytes

    gcloud storage rm --recursive "$gs" >/dev/null 2>&1 || true
    if ! bq --project_id="$RUM_GCP_PROJECT" extract --destination_format=PARQUET \
            --compression=SNAPPY "$proj:rumarchive.$tbl\$$day" "$gs/*.parquet" >/dev/null 2>&1; then
        warn "$feed $day: extract failed"; return 1
    fi

    # The Parquet columns are whatever that feed has; the table is the union of all feeds. Naming
    # them explicitly in the INSERT is what makes the row sparse - ClickHouse defaults the rest to
    # NULL, which is the honest value for "this feed does not publish that metric".
    cols="$(ch_query "DESCRIBE s3('$url', Parquet) FORMAT TSV" 2>/dev/null | cut -f1)" || {
        warn "$feed $day: could not read the exported parquet"; return 1; }
    [ -n "$cols" ] || { warn "$feed $day: export was empty"; gcloud storage rm --recursive "$gs" >/dev/null 2>&1; return 1; }
    lower="$(tr 'A-Z' 'a-z' <<<"$cols" | paste -sd,)"
    upper="$(paste -sd, <<<"$cols")"

    # NOT every target has a `feed` column. rum_archive_page_loads is the union of five upstream
    # feeds and needs one to say which; rum_archive_resources has exactly one feed, so its schema
    # has none, and prepending it unconditionally made every resources day fail with
    # NO_SUCH_COLUMN_IN_TABLE - invisibly, because the insert's stderr went to /dev/null. That is
    # why that table was empty while the other two were full.
    local feed_col="" feed_val=""
    if [ "$(ch_query "SELECT count() FROM system.columns
                      WHERE database = '$DB' AND table = '$target' AND name = 'feed'" 2>/dev/null)" = 1 ]; then
        feed_col="feed, "; feed_val="'$feed', "
    fi
    local err
    err="$(ch --query_id "$qid" --query "
            INSERT INTO \`$DB\`.\`$target\` (${feed_col}$lower, retrieved_at)
            SELECT ${feed_val}$upper, now() FROM s3('$url', Parquet)" 2>&1 >/dev/null)" || {
        # Say WHY. A bare "insert failed" cost an afternoon of bisecting a loader that was one
        # column name away from working.
        warn "$feed $day: insert failed: $(printf '%s' "$err" | grep -m1 -oE 'Code: [0-9]+.*' | cut -c1-160)"
        drop_parts_of "$target" "$qid"
        gcloud storage rm --recursive "$gs" >/dev/null 2>&1 || true
        return 1
    }
    ch_query "SYSTEM FLUSH LOGS query_log" >/dev/null 2>&1 || true
    rows="$(ch_query "SELECT written_rows FROM system.query_log WHERE query_id='$qid' AND type='QueryFinish' ORDER BY event_time DESC LIMIT 1" 2>/dev/null)"
    bytes="$(gcloud storage du -s "$gs" 2>/dev/null | awk '{print $1+0}')"
    gcloud storage rm --recursive "$gs" >/dev/null 2>&1 || true
    ch_query "INSERT INTO \`$DB\`.rum_archive_days VALUES
        ('$feed', '$target', parseDateTimeBestEffort('$day'), $bq_rows, ${rows:-0}, ${bytes:-0}, now())"
    log "$feed $day: $(printf "%'d" "${rows:-0}") rows"
}
