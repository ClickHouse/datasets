# The RUM Archive (https://rumarchive.com), read out of BigQuery by exporting to GCS first.
#
# Through the bigquery() table function, with the BigQuery Storage Read API
# (`bigquery_use_storage_read_api`, ClickHouse#137565). Until 2026-12-05 it could not be: that
# function read through `tabledata.list` at 815 rows/s on the Akamai page-loads table - 25 days
# for that table alone - so each day-partition was exported to GCS as Parquet with `bq extract`
# and read back from there. The Storage Read API is Arrow over parallel streams and removes the
# staging bucket along with the export; the day is a pushed-down WHERE on the partitioning column
# rather than a partition decorator. See docs/task-bigquery-storage-read-api.md.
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
    local qid="rum-$feed-$day" cols lower upper rows coll
    # Each feed's project has its own named collection, because each holds the credentials for
    # that project; lib/bigquery-credentials.sh writes both.
    case "$proj" in
        akamai-mpulse-rumarchive) coll=rum_akamai ;;
        cf-open-web-performance)  coll=rum_cloudflare ;;
        *) warn "$feed $day: no named collection for the project $proj"; return 1 ;;
    esac
    # The day the extract used to name with a partition decorator (`table$YYYYMMDD`) is a WHERE
    # on the partitioning column now, and it is pushed down to BigQuery.
    local src="bigquery($coll, dataset='rumarchive', table='$tbl')"
    local where="DATE = toDate('${day:0:4}-${day:4:2}-${day:6:2}')"

    # The Parquet columns are whatever that feed has; the table is the union of all feeds. Naming
    # them explicitly in the INSERT is what makes the row sparse - ClickHouse defaults the rest to
    # NULL, which is the honest value for "this feed does not publish that metric".
    cols="$(ch_query "DESCRIBE $src FORMAT TSV" 2>/dev/null | cut -f1)" || {
        warn "$feed $day: could not read the schema from BigQuery"; return 1; }
    [ -n "$cols" ] || { warn "$feed $day: BigQuery returned no schema"; return 1; }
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
            SELECT ${feed_val}$upper, now() FROM $src WHERE $where
            SETTINGS bigquery_use_storage_read_api = 1, max_threads = ${RUM_BQ_THREADS:-16}" 2>&1 >/dev/null)" || {
        # Say WHY. A bare "insert failed" cost an afternoon of bisecting a loader that was one
        # column name away from working.
        warn "$feed $day: insert failed: $(printf '%s' "$err" | grep -m1 -oE 'Code: [0-9]+.*' | cut -c1-160)"
        drop_parts_of "$target" "$qid"
        return 1
    }
    ch_query "SYSTEM FLUSH LOGS query_log" >/dev/null 2>&1 || true
    rows="$(ch_query "SELECT written_rows FROM system.query_log WHERE query_id='$qid' AND type='QueryFinish' ORDER BY event_time DESC LIMIT 1" 2>/dev/null)"
    # No export to measure any more. This used to be the size of the Parquet in GCS, which was
    # an artefact of the transport rather than a property of the day; nothing reads it except the
    # ledger, and recording 0 is honest where guessing a number would not be.
    local bytes=0
    ch_query "INSERT INTO \`$DB\`.rum_archive_days VALUES
        ('$feed', '$target', parseDateTimeBestEffort('$day'), $bq_rows, ${rows:-0}, ${bytes:-0}, now())"
    log "$feed $day: $(printf "%'d" "${rows:-0}") rows"
}
