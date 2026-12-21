#!/usr/bin/env bash
# Installs the BigQuery and GCS credentials that `crux` and `rum_archive` need, from environment
# variables set in config.env. See docs/bigquery-credentials.md for the gcloud commands that
# produce them.
#
#   lib/bigquery-credentials.sh            install and activate
#   lib/bigquery-credentials.sh --check    verify every step, naming the fix for each failure
#
# Expected in config.env (git-ignored, machine-local):
#
#   BQ_SA_KEY_FILE          path to the service-account JSON   /etc/datasets/gcp-crux-key.json
#   BQ_BILLING_PROJECT      project the extract jobs run in    clickhouse-public-datasets
#   GCS_STAGING_BUCKET      bucket name, no gs://              crux-staging-...
#   GCS_HMAC_ACCESS_KEY_ID  HMAC key for the S3-compatible endpoint
#   GCS_HMAC_SECRET         its secret
#
# Everything is a service account on purpose. An interactive `gcloud auth login` was in this path
# for a while and its token expired inside 24 hours - a Workspace session policy - which stalled
# the CrUX backfill daily. The service account needs roles/bigquery.jobUser on BQ_BILLING_PROJECT:
# reading a public table's data needs no role at all, but an extract is a *job*, and jobs are
# created in the project that pays for them. jobUser is the whole requirement - bigquery.user also
# grants dataset creation, which nothing here does.
#
# BQ_BILLING_PROJECT does not have to be the project that owns the service account. Ours is
# Terraform-managed and no human on it can call setIamPolicy, so the grant was made on a project
# where we can: support-services-377714. Any project the account can create jobs in will do.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
load_config

check=0; [ "${1:-}" != "--check" ] || check=1
GCLOUD="${GCLOUD:-$REPO_ROOT/google-cloud-sdk/bin/gcloud}"
BQ="${BQ:-$REPO_ROOT/google-cloud-sdk/bin/bq}"
# bq shells out to gcloud for authentication and finds it on PATH, not from its own directory.
# Without this every bq call fails with "'gcloud' not found but is required for authentication" -
# which the job check below swallowed and reported as a missing IAM role, sending the reader off
# to grant a permission they already had.
PATH="$(dirname "$GCLOUD"):$PATH"; export PATH
key="${BQ_SA_KEY_FILE:-/etc/datasets/gcp-crux-key.json}"
billing="${BQ_BILLING_PROJECT:-}"
bucket="${GCS_STAGING_BUCKET:-}"

# One named collection per source project. Overriding `dataset` and `table` at the call site needs
# no privilege, but overriding `project` requires SHOW NAMED COLLECTIONS SECRETS, which the
# default user cannot grant itself - hence one collection per project rather than one with an
# override.
COLLECTIONS="${BQ_COLLECTIONS:-crux_bq:chrome-ux-report rum_akamai:akamai-mpulse-rumarchive rum_cloudflare:cf-open-web-performance deps_dev_bq:bigquery-public-data}"

# Returns 0 deliberately: every check should run and report, so one missing role does not hide
# the next. The exit status comes from `rc` at the end.
sa_email() { $SUDO python3 -c "import json;print(json.load(open('$key'))['client_email'])" 2>/dev/null || echo '<service-account>'; }
fail() { echo "FAIL  $1" >&2; echo "      fix: $2" >&2; rc=1; return 0; }
ok()   { echo "ok    $1"; }

missing=()
for v in BQ_SA_KEY_FILE BQ_BILLING_PROJECT GCS_STAGING_BUCKET GCS_HMAC_ACCESS_KEY_ID GCS_HMAC_SECRET; do
    [ -n "${!v:-}" ] || missing+=("$v")
done
if [ ${#missing[@]} -gt 0 ]; then
    echo "missing from config.env: ${missing[*]}" >&2
    echo "see docs/bigquery-credentials.md for what to run and what to set" >&2
    exit 1
fi

if [ "$check" = 1 ]; then
    rc=0
    set +e
    $SUDO test -r "$key" && ok "key file readable: $key" \
        || fail "cannot read $key" "gcloud iam service-accounts keys create ...; see the doc"
    "$GCLOUD" auth print-access-token >/dev/null 2>&1 && ok "gcloud can mint a token" \
        || fail "gcloud has no usable credentials" "lib/bigquery-credentials.sh (without --check)"
    # The permission that is actually usually missing. A dry-run query is the cheapest job.
    # The error is kept and reported: "bq cannot run" and "bq ran and was refused" need different
    # fixes, and reporting the first as the second is how an afternoon disappears.
    if bqerr="$("$BQ" --project_id="$billing" query --nouse_legacy_sql --dry_run 'SELECT 1' 2>&1)"; then
        ok "the service account can create BigQuery jobs in $billing"
    elif [[ "$bqerr" == *"not found but is required"* ]]; then
        fail "bq cannot authenticate: $(head -1 <<<"$bqerr")" \
             "put $(dirname "$GCLOUD") on PATH before running bq"
    else
        fail "cannot create a BigQuery job in $billing: $(head -2 <<<"$bqerr" | tr '\n' ' ')" \
             "gcloud projects add-iam-policy-binding $billing --member serviceAccount:$(sa_email) --role roles/bigquery.jobUser"
    fi
    if echo probe | "$GCLOUD" storage cp - "gs://$bucket/.credcheck" >/dev/null 2>&1 \
       && "$GCLOUD" storage rm "gs://$bucket/.credcheck" >/dev/null 2>&1; then
        ok "can write and delete in gs://$bucket"
    else
        fail "cannot write to gs://$bucket" \
             "gcloud storage buckets add-iam-policy-binding gs://$bucket --member serviceAccount:$(sa_email) --role roles/storage.objectAdmin"
    fi
    # Derived from COLLECTIONS, never written out again. On 2026-12-21 this check was a hardcoded
    # list of the original three and reported "all three named collections" while deps_dev_bq -
    # added to COLLECTIONS weeks earlier but never installed, because nobody re-ran this script -
    # was missing, and deps_dev's import died with "There is no named collection `deps_dev_bq`".
    # A check that cannot see a new entry is worse than no check: it says the thing is fine.
    want="$(for spec in $COLLECTIONS; do printf "'%s'," "${spec%%:*}"; done)"
    n="$(ch_query "SELECT count() FROM system.named_collections WHERE name IN (${want%,})" 2>/dev/null || echo 0)"
    total="$(set -- $COLLECTIONS; echo $#)"
    [ "${n:-0}" = "$total" ] && ok "ClickHouse has all $total named collections" \
        || fail "ClickHouse has $n of $total named collections" "lib/bigquery-credentials.sh"
    # Existing is not the same as working. The collection having the right *shape* was true on
    # 2026-10-16 while every read through it returned 403, because it carried a billing_project
    # the service account may not charge reads to. So the last check actually reads something.
    cherr="$(ch_query "DESCRIBE bigquery(crux_bq, dataset = 'all', table = '$(date -u -d '2 months ago' +%Y%m)') FORMAT TSV" 2>&1)"
    if [[ "$cherr" == origin* ]]; then
        ok "ClickHouse can read BigQuery through the collection"
    elif [[ "$cherr" == *serviceusage* || "$cherr" == *USER_PROJECT_DENIED* ]]; then
        fail "ClickHouse's BigQuery reads are charged to a project the account may not use" \
             "remove billing_project from /etc/clickhouse-server/config.d/bigquery.yaml, or grant roles/serviceusage.serviceUsageConsumer on it"
    else
        fail "ClickHouse cannot read BigQuery: $(printf '%s' "$cherr" | grep -oE '\"message\": \"[^\"]*\"' | head -1 | cut -c1-140)" \
             "lib/bigquery-credentials.sh, then check the service account still has bigquery.dataViewer on the public dataset"
    fi
    exit $rc
fi

# No billing_project here, deliberately. These collections are used only to *read* public tables,
# and a read of a public table needs no project at all - but naming one makes ClickHouse send it
# as the user project, and that requires roles/serviceusage.serviceUsageConsumer on it. Writing
# BQ_BILLING_PROJECT in here on 2026-10-16 broke every crux_month_exists with "Caller does not
# have required permission to use project support-services-377714" while bq, which takes the
# billing project from --project_id at the call site, carried on working. The project that pays
# for a *job* and the project a *read* is attributed to are not the same question.
$SUDO python3 - "$key" $COLLECTIONS <<'PY' | $SUDO tee /etc/clickhouse-server/config.d/bigquery.yaml >/dev/null
import json, sys
key = open(sys.argv[1]).read()
print("# Generated by lib/bigquery-credentials.sh. Contains a private key: do not copy into the repo.")
print("named_collections:")
for spec in sys.argv[2:]:
    name, project = spec.split(":", 1)
    print(f"  {name}:")
    print(f"    project: {project}")
    # json.dumps of the file's text is one line with every quote and newline escaped, which is a
    # valid YAML double-quoted scalar as-is.
    print(f"    service_account_key: {json.dumps(key)}")
PY

# Endpoint-scoped rather than a named collection: ClickHouse attaches these to any s3() URL under
# the prefix automatically, so the loaders name no credential and need no grant.
$SUDO tee /etc/clickhouse-server/config.d/gcs.yaml >/dev/null <<YAML
# Generated by lib/bigquery-credentials.sh. Contains an HMAC secret: do not copy into the repo.
s3:
  gcs_staging:
    endpoint: 'https://storage.googleapis.com/${GCS_STAGING_BUCKET}/'
    access_key_id: '${GCS_HMAC_ACCESS_KEY_ID}'
    secret_access_key: '${GCS_HMAC_SECRET}'
YAML

for f in bigquery.yaml gcs.yaml; do
    $SUDO chown root:clickhouse "/etc/clickhouse-server/config.d/$f"
    $SUDO chmod 0640 "/etc/clickhouse-server/config.d/$f"
done
$SUDO rm -f /etc/clickhouse-server/config.d/crux-bigquery.yaml /etc/clickhouse-server/config.d/crux-gcs.yaml
ch_query "SYSTEM RELOAD CONFIG" >/dev/null

# gcloud and bq run as the service account too, so `bq extract` needs no interactive login.
tmp="$(mktemp)"; $SUDO cat "$key" > "$tmp"
"$GCLOUD" auth activate-service-account --key-file="$tmp" --project="$billing" >/dev/null 2>&1 \
    || { shred -u "$tmp"; die "could not activate the service account for gcloud"; }
shred -u "$tmp"

log "installed: 2 config files, named collections reloaded, gcloud running as the service account"
log "verify with: lib/bigquery-credentials.sh --check"
