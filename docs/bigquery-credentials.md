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

It does not have to be one project, either. Here it is two: the service account and the bucket
live in `clickhouse-public-datasets`, and the job-creation grant is on `support-services-377714`,
because `clickhouse-public-datasets` is Terraform-managed and nobody — `roles/editor` included —
can call `setIamPolicy` on it. See *When you cannot grant IAM on your own project* below.

```bash
PROJECT=clickhouse-public-datasets          # owns the service account and the bucket
BILLING=support-services-377714             # pays for and hosts the extract jobs; may be $PROJECT
SA="crux-reader@${PROJECT}.iam.gserviceaccount.com"
BUCKET="gs://crux-staging-${PROJECT}"

gcloud config set project "$PROJECT"
gcloud services enable bigquery.googleapis.com storage.googleapis.com

gcloud iam service-accounts create crux-reader --display-name "ClickHouse datasets BigQuery reader"

# roles/bigquery.jobUser is the one that matters, and the one that was missing for weeks. Reading
# a public table's *data* needs nothing (public datasets grant that to any authenticated caller),
# but running an extract is a *job*, and jobs are created in the project that pays for them.
# Without this the loader can read at 23 rows/s through the REST API and nothing else.
#
# jobUser, not user: roles/bigquery.user additionally grants dataset creation, which nothing here
# does. Grant it on the *billing* project, which is the one --project_id names at every call site.
gcloud projects add-iam-policy-binding "$BILLING" \
    --member "serviceAccount:$SA" --role roles/bigquery.jobUser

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
BQ_BILLING_PROJECT=support-services-377714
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

## When you cannot grant IAM on your own project

```
ERROR: (gcloud.projects.add-iam-policy-binding) [you@example.com] does not have permission to
access projects instance [clickhouse-public-datasets:setIamPolicy] (or it may not exist)
```

`setIamPolicy` is not in `roles/editor`, and on a Terraform-managed project it is usually held by
nobody interactive at all — granting it by hand would be reverted by the next apply. Three ways
out, cheapest first:

1. **Grant the role on a different project you do administer** and point `BQ_BILLING_PROJECT` at
   it. BigQuery job creation is a project-level permission with no resource-level equivalent, so
   this is the only purely local fix. The service account, the key, the bucket and the data all
   stay where they are; only the jobs move. This is what we did.
2. **Ask the project's owners**, or send a PR to the Terraform that defines it.
3. GCS is easier: bucket IAM *is* resource-level, so
   `gcloud storage buckets add-iam-policy-binding` works for anyone with `storage.admin` on the
   bucket, with no project-level grant at all.

Verify a grant landed without running a job:

```bash
gcloud projects get-iam-policy "$BILLING" --flatten='bindings[].members' \
    --filter="bindings.members:$SA" --format='table(bindings.role)'
```

## `bq` needs `gcloud` on PATH

```
BigQuery error in query operation: 'gcloud' not found but is required for authentication
```

`bq` shells out to `gcloud` for its token and looks for it on `PATH`, not next to its own
binary — so calling `google-cloud-sdk/bin/bq` by absolute path fails even though `gcloud` is
right there. `lib/bigquery-credentials.sh` prepends the SDK's `bin` to `PATH` for this reason,
and anything else that calls `bq` directly must do the same. The message is easy to mistake for
a missing role; `--check` now reports the two cases separately.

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
BigQuery **job** in `BQ_BILLING_PROJECT` (the permission that is usually missing), it can write to
and read from the staging bucket, and ClickHouse can see both named collections. Each failure
names the command that fixes it, and the job check reports BigQuery's own error rather than
assuming the cause.
