# Credentials for the BigQuery-backed datasets

`crux` and `rum_archive` read Google BigQuery. Two of them need credentials, and this is the one
place that says which, why, and what to set.

**Everything here is a service account.** There was an interactive `gcloud auth login` in the loop
for a while and it is not viable: the token expired inside 24 hours — a Workspace session policy,
most likely — so the CrUX backfill stalled every single day. A service account with the right
role does not expire.

## What to run

Once, in a project **you can grant IAM on**. It does not have to be the project that owns the
data: CrUX and the RUM Archive live in Google's own public projects, and yours only supplies the
identity, the quota and the staging bucket.

```bash
PROJECT=clickhouse-public-datasets          # or any project you administer
SA="crux-reader@${PROJECT}.iam.gserviceaccount.com"
BUCKET="gs://crux-staging-${PROJECT}"

gcloud config set project "$PROJECT"
gcloud services enable bigquery.googleapis.com storage.googleapis.com

gcloud iam service-accounts create crux-reader --display-name "ClickHouse datasets BigQuery reader"

# roles/bigquery.user is the one that matters, and the one that was missing for weeks. Reading a
# public table's *data* needs nothing (public datasets grant that to any authenticated caller),
# but running an extract job is a job, and jobs are created in your project. Without this the
# loader can read at 23 rows/s through the REST API and nothing else.
gcloud projects add-iam-policy-binding "$PROJECT" \
    --member "serviceAccount:$SA" --role roles/bigquery.user

# Staging bucket for the exports. The loader deletes each export as soon as it is read, so this
# holds only what is in flight - a few hundred GB at the default concurrency.
gcloud storage buckets create "$BUCKET" --location US --uniform-bucket-level-access
gcloud storage buckets add-iam-policy-binding "$BUCKET" \
    --member "serviceAccount:$SA" --role roles/storage.objectAdmin

# The key ClickHouse signs its BigQuery requests with.
gcloud iam service-accounts keys create /tmp/crux-sa.json --iam-account "$SA"
sudo install -D -m 0640 -o root -g clickhouse /tmp/crux-sa.json /etc/datasets/gcp-crux-key.json
shred -u /tmp/crux-sa.json

# ClickHouse reads the exported Parquet over the S3-compatible GCS endpoint, which wants HMAC
# rather than a service-account key. This prints an accessId and a secret.
gcloud storage hmac create "$SA"
```

## What to put in `config.env`

`config.env` is git-ignored and machine-local, which is why the secret lives there and not here.

```sh
BQ_SA_KEY_FILE=/etc/datasets/gcp-crux-key.json
BQ_BILLING_PROJECT=clickhouse-public-datasets
GCS_STAGING_BUCKET=crux-staging-clickhouse-public-datasets
GCS_HMAC_ACCESS_KEY_ID=GOOG1E...
GCS_HMAC_SECRET=...
```

Then render them into ClickHouse:

```
lib/bigquery-credentials.sh
```

That writes `/etc/clickhouse-server/config.d/bigquery.yaml` (a named collection per source
project, so the private key never appears in a query) and
`/etc/clickhouse-server/config.d/gcs.yaml` (endpoint-scoped HMAC, so the loader names no
credential at all), reloads the config, and activates the service account for `gcloud`/`bq`.

## The same rule applies to S3

`arxiv` reads a requester-pays bucket and follows the same pattern: credentials and the
`x-amz-request-payer: requester` header both live in an endpoint-scoped server config, so neither
appears at the call site. ClickHouse supports the header as a table-function argument —
`s3(url, key, secret, headers('x-amz-request-payer' = 'requester'))` — but using it that way puts
the secret in `system.query_log`.

## Why the key is never in a query

`bigquery(..., service_account_key = '<json>')` works and should not be used. It puts the private
key into `system.query_log`, into any error message the server prints, and into the shell history
of whoever ran it. That happened here once and cost a key rotation. Named collections and
endpoint-scoped S3 credentials are referenced by name, so the secret stays in a root-owned file
that only the `clickhouse` user can read.

## Checking it works

```
lib/bigquery-credentials.sh --check
```

Verifies, in order: the key file is readable, the service account can mint a token, it can run a
BigQuery **job** (the permission that is usually missing), it can write to and read from the
staging bucket, and ClickHouse can see both named collections. Each failure names the command
that fixes it.
