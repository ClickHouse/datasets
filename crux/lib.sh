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
# Reads go through the BigQuery REST tabledata.list API, which is row-paginated JSON rather than a
# bulk export. Measured here: 7,821 rows/s and 10.6 KB/row on the wire, so a recent month (25 M
# rows) is about an hour and 0.27 TB, and all 107 months are 2.19 billion rows, ~23 TB and ~78
# hours single-threaded. CRUX_JOBS months run at once. Egress is billed to the service account's
# project, so this is not a free dataset to load - watch the GCP billing console after the first
# month rather than after the hundredth.

CRUX_BQ_PROJECT="${CRUX_BQ_PROJECT:-chrome-ux-report}"
CRUX_BQ_DATASET="${CRUX_BQ_DATASET:-all}"
CRUX_COLLECTION="${CRUX_COLLECTION:-crux_bq}"
# Newest first. The recent months are the ones anyone is waiting for, and loading them first means
# a billing signal arrives after an hour rather than after a week.
CRUX_ORDER="${CRUX_ORDER:-desc}"
CRUX_FIRST_MONTH="${CRUX_FIRST_MONTH:-201710}"

# crux_describe <yyyymm> <dest file> - that month's BigQuery schema, or non-zero if it has none.
# Doubles as the test for whether a month exists: there is no way to list tables through the table
# function, and probing with DESCRIBE costs one metadata call and needs no second credential path.
crux_describe() {
    ch_query "DESCRIBE bigquery($CRUX_COLLECTION, dataset='$CRUX_BQ_DATASET', table='$1') FORMAT TSV" \
        > "$2" 2>/dev/null || return 1
    [ -s "$2" ] || return 1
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

# crux_load_month <yyyymm> - one month of CrUX into crux_origins, then into the ledger.
crux_load_month() {
    local m="$1" t=crux_origins d rows bq_rows bq_bytes cols qid
    d="$WORK_DIR/describe-$m.tsv"
    crux_describe "$m" "$d" || { log "$m: no such table in BigQuery, skipping"; return 0; }
    cols="$(cut -f1 "$d" | paste -sd,)"
    read -r bq_rows bq_bytes <<<"$(crux_bq_meta "$m")"
    log "$m: $(printf "%'d" "${bq_rows:-0}") rows upstream, columns: $cols"

    # Deterministic per month so a retry's drop_parts_of finds the parts of the attempt it replaces.
    qid="crux-$m"
    if ! ch --query_id "$qid" --query "INSERT INTO \`$DB\`.\`$t\` $(python3 "$DATASET_DIR/projection.py" "$m" "$d")"; then
        warn "$m: insert failed, removing its parts"
        drop_parts_of "$t" "$qid"
        rm -f "$d"
        return 1
    fi
    ch_query "SYSTEM FLUSH LOGS query_log" >/dev/null 2>&1 || true
    rows="$(ch_query "SELECT written_rows FROM system.query_log WHERE query_id='$qid' AND type='QueryFinish' ORDER BY event_time DESC LIMIT 1" 2>/dev/null)"
    ch_query "INSERT INTO \`$DB\`.crux_months VALUES (
        toDate('${m:0:4}-${m:4:2}-01'), '$m', ${bq_rows:-0}, ${bq_bytes:-0}, ${rows:-0},
        splitByChar(',', '$cols'), now())"
    rm -f "$d"
    log "$m: $(printf "%'d" "${rows:-0}") rows loaded"
}
