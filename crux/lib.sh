# The Chrome UX Report, read straight out of BigQuery with ClickHouse's bigquery() table function.
# https://developer.chrome.com/docs/crux/bigquery
#
# There is no anonymous bulk mirror of CrUX. The community dumps (zakird/crux-top-lists,
# crissyfield/crux-dumps) carry origin and rank only, from 202102, and the CrUX History API serves
# 25 weeks per origin behind a key. The histograms this dataset is for exist in exactly one place:
# the public BigQuery tables under `chrome-ux-report`, which require an authenticated caller even
# though the data is public.
#
# Credentials therefore come from a service account, installed into a ClickHouse named collection
# by crux/install-credentials.sh so that the private key never appears in a query. See that script
# for why that matters.
#
# Reads do NOT go through the bigquery() table function. Measured on this machine, that reads a
# CrUX monthly table at 23 rows/s - a CrUX row carries about twelve thousand nested JSON objects
# across its histograms, and tabledata.list serves them as row-oriented JSON over sequential
# pagination. One month would take thirteen days and the 107-month history roughly three thousand
# years. See docs/bigquery-table-function-throughput.md.
#
# Instead BigQuery exports each month to GCS as Parquet - `bq extract`, which runs server-side,
# is free, and took 13 seconds for a 26-million-row month - and ClickHouse reads that back over
# the S3-compatible endpoint at 9,423 rows/s, 410x faster. The staging copy is deleted as soon as
# the month is in. Parquet is also far smaller than the JSON would have been: 55 GiB for a month
# BigQuery accounts as 1,075 GB, so the whole history moves about 4.5 TB rather than 23 TB.
#
# Egress is billed to the service account's project, and the user has approved it.
#
# Everything here is the same service account: ClickHouse reads the exported Parquet as it
# (lib/bigquery-credentials.sh keeps the key out of every query, and the GCS HMAC secret is
# endpoint-scoped in the same place) and `bq` runs the extract as it too. That took a second
# project to arrange - clickhouse-public-datasets is Terraform-managed and nobody interactive can
# call setIamPolicy on it - so the jobs are created in BQ_BILLING_PROJECT, which is
# support-services-377714 here, while the data and the bucket stay put. An interactive gcloud user
# was in this path for a while and its token expired daily; see docs/bigquery-credentials.md.

CRUX_BQ_PROJECT="${CRUX_BQ_PROJECT:-chrome-ux-report}"
CRUX_BQ_DATASET="${CRUX_BQ_DATASET:-all}"
CRUX_COLLECTION="${CRUX_COLLECTION:-crux_bq}"
# Newest first. The recent months are the ones anyone is waiting for, and loading them first means
# a billing signal arrives after an hour rather than after a week.
# Three months at a time, not six. Each month's INSERT holds 13-15 GB: a CrUX row carries up to
# eleven histograms of 600-1,200 bins, so a single insert block is enormous even though the
# Parquet on disk is modest. At six concurrent months ClickHouse reached 148 GB of the machine's
# 247 and the kernel started killing processes; at three it sits around 45 GB and leaves room for
# census, openintel and rum_archive on the same machine. The ceiling here is memory, not network
# - inbound was 365 MB/s of a 1,553 MB/s link when this went wrong.
CRUX_JOBS_DEFAULT=3
# Four settings, each for a measured reason. Measured 2026-10-16 against the 202509 export
# (10,761 Parquet files, 61 GB, 25.7 million rows) by loading slices of it into a scratch table
# on the local disk and reading memory_usage back out of query_log.
#
#   max_threads        The one that matters, and not for the reason you would guess. At 8 the
#                      memory a single INSERT needs *grows with the number of files in the glob*:
#                      8.93 GiB over 100 files, 12.22 GiB over 300, and 18.63 GiB - the cap - at
#                      some point inside the 10,761 of a whole month, which is how the first run
#                      against this export died. At 2 it is flat: 4.68 GiB over 100 files, 4.45
#                      over 300, 4.65 over 1,000. So no setting makes 8 safe for a full month,
#                      and 2 is safe for any month. It costs 1.6x on a 300-file slice and far
#                      less than that over a month, because the limit is the GCS read, not the
#                      CPU: 1,000 files took 164 s, so a month is about half an hour.
#   max_memory_usage   A belt-and-braces cap so one pathological month cannot take the server down
#                      with it. 20 GB against a measured 4.65 is 4.3x of headroom, which is the
#                      point - it is a backstop, not a budget.
#   min_insert_block_* A month's export is ten thousand Parquet files of ~2,400 rows, and without
#                      coalescing each block became its own part: 3,762 parts of 17 MiB for one
#                      month, so three concurrent months put 11,000 parts against a
#                      parts_to_throw_insert of 3,000 and the run died of TOO_MANY_PARTS.
#
#                      But 200,000 rows a block then blew the other way: a CrUX row carries up to
#                      eleven histograms of 600-1,200 bins - 26 KB a row in memory - so a block
#                      reached 29.94 GiB and hit the memory cap. 50,000 is the balance: 31 parts
#                      per 1,000 files, so about 330 a month and 1,000 across three concurrent
#                      months, comfortably under the limit. Lowering it further trades parts for
#                      memory one-for-one (10,000 rows gives 3.85 GiB at max_threads 8) and is
#                      not needed now that max_threads does the work.
CRUX_INSERT_SETTINGS="${CRUX_INSERT_SETTINGS:---max_memory_usage 20000000000 --max_threads 2 --min_insert_block_size_rows 50000 --min_insert_block_size_bytes 1000000000}"
CRUX_ORDER="${CRUX_ORDER:-desc}"
CRUX_FIRST_MONTH="${CRUX_FIRST_MONTH:-201710}"
# Credentials and the staging bucket come from config.env - see docs/bigquery-credentials.md for
# the gcloud commands that create them and the variables to set:
#
#   BQ_SA_KEY_FILE, BQ_BILLING_PROJECT, GCS_STAGING_BUCKET,
#   GCS_HMAC_ACCESS_KEY_ID, GCS_HMAC_SECRET
#
# then `lib/bigquery-credentials.sh` installs them and `--check` verifies them. The service
# account needs roles/bigquery.jobUser on BQ_BILLING_PROJECT: an extract is a job, and jobs are
# created in the project that pays for them, not in the one that owns the data.
CRUX_GCP_PROJECT="${CRUX_GCP_PROJECT:-${BQ_BILLING_PROJECT:-}}"
CRUX_BUCKET="${CRUX_BUCKET:-gs://${GCS_STAGING_BUCKET:-}}"
CRUX_BUCKET_HTTP="${CRUX_BUCKET_HTTP:-https://storage.googleapis.com/${GCS_STAGING_BUCKET:-}}"
export PATH="$PATH:$REPO_ROOT/google-cloud-sdk/bin"

# crux_month_exists <yyyymm> - does BigQuery have this month? One metadata call, no job.
crux_month_exists() {
    ch_query "DESCRIBE bigquery($CRUX_COLLECTION, dataset='$CRUX_BQ_DATASET', table='$1') FORMAT TSV" \
        >/dev/null 2>&1
}

# crux_all_months - every YYYYMM from CRUX_FIRST_MONTH to this month, newest first by default.
crux_all_months() {
    python3 -c "
import datetime, sys
first, order = '$CRUX_FIRST_MONTH', '$CRUX_ORDER'
now = datetime.date.today()
ms = []
y, m = int(first[:4]), int(first[4:])
while (y, m) <= (now.year, now.month):
    ms.append('%04d%02d' % (y, m))
    m += 1
    if m == 13: y, m = y + 1, 1
print('\n'.join(reversed(ms) if order == 'desc' else ms))"
}

# crux_loaded_months - what the ledger says is already in.
crux_loaded_months() {
    ch_query "SELECT bq_table FROM \`$DB\`.crux_months FINAL ORDER BY month" 2>/dev/null || true
}

# crux_bq_meta <yyyymm> - "<rows> <bytes>" from the BigQuery tables.get metadata, via the same
# service account key the named collection holds. Used to record what the month should contain so
# the monitor can tell a short load from a complete one.
crux_bq_meta() {
    local key="${CRUX_SA_KEY_FILE:-/etc/datasets/gcp-crux-key.json}"
    $SUDO python3 - "$key" "$CRUX_BQ_PROJECT" "$CRUX_BQ_DATASET" "$1" <<'PY' 2>/dev/null || echo "0 0"
import base64, json, sys, time, urllib.parse, urllib.request
key = json.load(open(sys.argv[1]))
def b64(d): return base64.urlsafe_b64encode(d).rstrip(b"=")
now = int(time.time())
claim = {"iss": key["client_email"], "scope": "https://www.googleapis.com/auth/bigquery.readonly",
         "aud": key["token_uri"], "iat": now, "exp": now + 3600}
signing_input = b64(json.dumps({"alg": "RS256", "typ": "JWT"}).encode()) + b"." + b64(json.dumps(claim).encode())
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import padding
pk = serialization.load_pem_private_key(key["private_key"].encode(), password=None)
jwt = signing_input + b"." + b64(pk.sign(signing_input, padding.PKCS1v15(), hashes.SHA256()))
tok = json.load(urllib.request.urlopen(sys.argv[1] and key["token_uri"], urllib.parse.urlencode(
    {"grant_type": "urn:ietf:params:oauth:grant-type:jwt-bearer", "assertion": jwt}).encode(), timeout=60))["access_token"]
url = "https://bigquery.googleapis.com/bigquery/v2/projects/%s/datasets/%s/tables/%s" % tuple(sys.argv[2:5])
d = json.load(urllib.request.urlopen(urllib.request.Request(url, headers={"Authorization": "Bearer " + tok}), timeout=60))
print(d.get("numRows", 0), d.get("numBytes", 0))
PY
}

# crux_load_month <yyyymm> - export one month to GCS, read it into a staging table of its own,
# move it in once it is complete, record it, and delete both staging copies - the Parquet in GCS
# and the table. The projection is generated from the *Parquet* schema rather than the BigQuery one; the
# column names and the struct member names survive the export, so projection.py needs no changes,
# but the types differ slightly (histogram structs come back non-Nullable) and it is the exported
# shape that has to be mapped.
crux_load_month() {
    local m="$1" t=crux_origins d rows bq_rows bq_bytes cols qid gs url bytes
    crux_month_exists "$m" || { log "$m: no such table in BigQuery, skipping"; return 0; }
    gs="$CRUX_BUCKET/crux/$m"; url="$CRUX_BUCKET_HTTP/crux/$m/*.parquet"
    d="$WORK_DIR/describe-$m.tsv"; qid="crux-$m"
    read -r bq_rows bq_bytes <<<"$(crux_bq_meta "$m")"

    gcloud storage rm --recursive "$gs" >/dev/null 2>&1 || true
    log "$m: exporting $(printf "%'d" "${bq_rows:-0}") rows to $gs"
    # The error is kept and printed. It used to go to /dev/null, and on 2026-10-16 that cost 77
    # months: gcloud's active account reverted to the interactive user, whose token had expired,
    # and every extract failed with "Your current active account does not have any valid
    # credentials" while the log said only "extract failed". A cause that is not in the log is a
    # cause somebody has to reproduce by hand.
    local bqerr
    if ! bqerr="$(bq --project_id="$CRUX_GCP_PROJECT" extract --destination_format=PARQUET \
            --compression=SNAPPY "chrome-ux-report:all.$m" "$gs/*.parquet" 2>&1)"; then
        warn "$m: extract failed: $(printf '%s' "$bqerr" | grep -viE '^$|^waiting on' | head -2 | tr '\n' ' ')"
        case "$bqerr" in
            *"valid credentials"*|*"not found but is required"*|*"Reauthentication"*)
                warn "$m: this is an authentication failure, not a data problem - run lib/bigquery-credentials.sh" ;;
        esac
        return 1
    fi
    bytes="$(gcloud storage du -s "$gs" 2>/dev/null | awk '{print $1+0}')"

    ch_query "DESCRIBE s3('$url', Parquet) FORMAT TSV" > "$d" 2>/dev/null || {
        warn "$m: could not read the exported parquet"; gcloud storage rm --recursive "$gs" >/dev/null 2>&1; return 1; }
    [ -s "$d" ] || { warn "$m: export was empty"; gcloud storage rm --recursive "$gs" >/dev/null 2>&1; return 1; }
    cols="$(cut -f1 "$d" | paste -sd,)"
    log "$m: $(numfmt --to=iec "${bytes:-0}") of parquet, columns: $cols"

    # THE MONTH IS BUILT IN A TABLE OF ITS OWN AND MOVED IN WHEN IT IS COMPLETE.
    #
    # A month is 25 million rows read from Parquet over the network and takes half an hour, and an
    # insert that dies at minute twenty has still committed most of it. Those rows have to go
    # before a retry, or the month is counted twice. drop_parts_of cannot do it here: it drops the
    # parts one query id wrote, and over half an hour the earliest of them are long since merged
    # into parts written by nobody. That is how 9.5 million rows of four months nobody asked for
    # ended up in this table. DROP PARTITION could do it when the month was a partition; no table
    # in this collection is partitioned any more, and a mutation is not an option on a
    # plain_rewritable disk.
    #
    # So the long, flaky half of the work writes into crux_origins_stage_<month>, where failure is
    # undone by dropping the table - exact, cheap, and true whatever the merges have done. Only a
    # month whose row count matches BigQuery's own is moved into crux_origins, in one atomic
    # MOVE PARTITION. Readers never see a partial month and the ledger never records one.
    #
    # The staging table also starts with no parts, so the long insert no longer competes with
    # crux_origins' merge backlog - which is what TOO_MANY_PARTS below was mostly about.
    local sel attempt out stage
    stage="${t}_stage_$m"
    sel="$(python3 "$DATASET_DIR/projection.py" "$m" "$d" \
          | sed "s|FROM bigquery($CRUX_COLLECTION, dataset='$CRUX_BQ_DATASET', table='$m')|FROM s3('$url', Parquet)|")"
    # TOO_MANY_PARTS is not a bad month, it is a table behind on merges - and failing the month
    # for it means failing every month for as long as the backlog lasts, which is how the first
    # full run died after 177 million rows. Wait for the merges and try again; anything else is a
    # real failure. Same shape as openintel's oi_insert.
    for attempt in 1 2 3 4 5 6; do
        create_staging "$t" "$stage" >/dev/null
        out="$(ch --query_id "$qid" $CRUX_INSERT_SETTINGS \
               --query "INSERT INTO \`$DB\`.\`$stage\` $sel" 2>&1)" && break
        # Everything the failed attempt wrote is in this table and nowhere else.
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$stage\`" >/dev/null 2>&1 || true
        case "$out" in
            *TOO_MANY_PARTS*)
                log "$m: behind on merges; waiting $((attempt * 180))s"
                sleep $((attempt * 180)) ;;
            *)  warn "$m: insert failed"; printf '%s\n' "$out" | head -3 >&2
                gcloud storage rm --recursive "$gs" >/dev/null 2>&1 || true
                rm -f "$d"; return 1 ;;
        esac
        if [ "$attempt" = 6 ]; then
            warn "$m: still behind on merges after six waits, giving up for this run"
            gcloud storage rm --recursive "$gs" >/dev/null 2>&1 || true
            rm -f "$d"; return 1
        fi
    done

    # Compact first, then count. crux_origins is a ReplacingMergeTree and so is its staging table,
    # so the OPTIMIZE FINAL inside compact_staging is the point at which two rows sharing a key
    # would collapse into one. Counting before it would record a number in the ledger that the move
    # then fails to deliver. CrUX has never produced such a pair - the monitor's count equality has
    # held for every month - and if it ever does, this fails the month instead of hiding it.
    compact_staging "$stage"

    # Count the rows themselves, not query_log: this is the number that decides whether the month
    # is published. BigQuery's own count for the month is what it has to match - the same equality
    # the monitor asserts for every loaded month, checked here before anything reaches crux_origins
    # rather than a day later.
    rows="$(ch_query "SELECT count() FROM \`$DB\`.\`$stage\`" 2>/dev/null)"
    if [ "${rows:-0}" = 0 ] || { [ "${bq_rows:-0}" != 0 ] && [ "${rows:-0}" != "${bq_rows}" ]; }; then
        warn "$m: staged $(printf "%'d" "${rows:-0}") rows, BigQuery reported $(printf "%'d" "${bq_rows:-0}"); not publishing this month"
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$stage\`" >/dev/null 2>&1 || true
        gcloud storage rm --recursive "$gs" >/dev/null 2>&1 || true
        rm -f "$d"; return 1
    fi
    # Atomic, and the only point at which crux_origins changes.
    append_from_staging "$t" "$stage"
    gcloud storage rm --recursive "$gs" >/dev/null 2>&1 || true
    ch_query "INSERT INTO \`$DB\`.crux_months VALUES (
        toDate('${m:0:4}-${m:4:2}-01'), '$m', ${bq_rows:-0}, ${bq_bytes:-0}, ${rows:-0},
        splitByChar(',', '$cols'), now())"
    rm -f "$d"
    log "$m: $(printf "%'d" "${rows:-0}") rows loaded"
}
