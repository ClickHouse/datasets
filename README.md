# Datasets for research and testing in ClickHouse

Public example datasets, shared and continuously updated in ClickHouse.

Every dataset is one or a few MergeTree tables stored on Cloudflare R2. Anyone can attach a single table, or the whole collection as a database, to their own ClickHouse server and query it in place: there is nothing to download or import, and the tables follow the source data as it is updated.

This repository holds, for each dataset, its description, the table definitions to attach, example queries, and the scripts that populate, update, and monitor it.

The datasets can also be browsed and queried without installing anything at [trillionrows.com](https://trillionrows.com/).

## Attaching the data

You need ClickHouse 26.11 or newer. It does not require any additional setup.

**The whole collection as a database** ([attach-database.sql](infra/reader/attach-database.sql):

```sql
ATTACH DATABASE datasets UUID 'e053c139-f7b8-4c82-acb7-6b259c5b19e8' ENGINE = Atomic
SETTINGS disk = disk(type = 's3_plain_rewritable',
                     endpoint = 'https://data.clickhouse.com/public-datasets/db/',
                     no_sign_request = true, readonly = true,
                     use_adaptive_timeouts = false, request_timeout_ms = 10000),
         lazy_load_tables = true;

SELECT count() FROM datasets.menus_menu_item_denorm;
```

That disk holds only the database's metadata: one small object per table. Each table inside it carries its own disk, pointing at that dataset's own prefix, so `lazy_load_tables` means attaching the database opens nothing else: a dataset's storage is read when one of its tables is first queried, and never for the datasets you do not touch. Attaching all 1,800 tables takes about three seconds.

To put a local cache in front of the whole collection, as play.clickhouse.com does, use [`infra/reader/attach-cached.sh`](infra/reader/attach-cached.sh).

Tables *added* to the collection after your server started are found by dropping the disk's metadata cache and re-attaching the database, which is cheap because that disk holds nothing but metadata:

```sql
DETACH DATABASE datasets;
SELECT name FROM system.disks WHERE path = 'db/';  -- __tmp_internal_6740253206599577...
SYSTEM DROP DISK METADATA CACHE '__tmp_internal_6740253206599577...';
ATTACH DATABASE datasets UUID '...' ENGINE = Atomic SETTINGS disk = disk(...), lazy_load_tables = true;
```

Restarting the server does the same thing with less ceremony.

The same data can be attached by any number of readers at the same time; only the writer machine of this project writes to the bucket.

## Datasets

Each dataset is a directory of this repository, with its own `README.md`. The list, with descriptions, sizes, and the time of the last update, is at [trillionrows.com](https://trillionrows.com/).

## Layout of the repository

```
config.env.example         credentials and endpoints (copy to config.env; never committed)
attach.sh                  prints the attach statements a third-party reader needs (no configuration required)
lib/                       shared shell library and tooling
  common.sh                config, logging, locking, prerequisites, ClickHouse and R2 helpers, monitoring asserts
  run.sh                   runs <dataset> populate|update|monitor locally or on the shared machine
  cron.sh                  generates /etc/cron.d/datasets from the script headers
  ec2.sh                   the shared EC2 machine (create/resize/exec via SSM), IAM bootstrap, spot fleets
  monitor-all.sh           runs all monitors, records results into datasets.monitoring
  record-stats.sh          records when every table last received rows, and its size, into datasets.table_stats
  record-stars.sh          copies the website's star counts from the private Cloud service into datasets.dataset_stars
  verify.sh                attaches a dataset anonymously in a throwaway clickhouse-local and runs its queries
  check-queries.sh         checks that every example query still resolves against the live schema
  list-text-indexes.sh     prints the table of text indexes of this README
  bulk-delete.py           deletes a bucket prefix through the bulk API
  table-uuid.sh            deterministic UUID for a table name
  writer-disks.sh          generates the writer's config.d: one writable disk per dataset
  publish.sh               writes the reader-facing database metadata into the bucket
  refresh-intervals.sh     sets each table's refresh_parts_interval from its dataset's update cadence
docs/                      notes worth keeping: problems found in ClickHouse and their status, measurements, and
                           surveys of datasets that could be added
infra/writer/              installation of the single writer ClickHouse server (config.d/users.d YAML, database),
                           and the monitoring, table_stats and dataset_stars tables
infra/reader/              attach-database.sql: the statement a third-party reader runs; attach-cached.sh and
                           prewarm.sh for a shared server; run.sh and watchdog.sh for the server behind the website
infra/aws/                 IAM policies and cloud-init for the machine
site/                      the website, served by ClickHouse itself (see site/README.md)
<dataset>/
  README.md                what the data is, where it comes from, license, update cadence, table sizes
  <table>.sql              one ATTACH TABLE statement per table (with UUID, disk and refresh settings)
  queries/NN_name.sql      commented example queries
  images/                  pictures the README shows (optional)
  populate/run.sh          initial load (idempotent / resumable)
  update/run.sh            keeps the data current (cron or daemon); absent for static datasets
  monitor/run.sh           quality checks: non-zero exit and a message when the data is stale or wrong
  lib.sh                   functions shared by populate and update (optional)
```

## Running the scripts

```bash
cp config.env.example config.env      # fill in R2, writer ClickHouse, AWS
lib/run.sh menus populate             # runs where you are (runner: inline)
lib/run.sh adsb populate              # runner: machine -> creates/uses the shared EC2 machine and runs there
lib/run.sh wikistat update            # one update step (cron does this on the machine)
lib/run.sh hackernews update          # a daemon; cron restarts it if it dies
lib/run.sh menus monitor              # quality checks; exit code != 0 means a problem
lib/monitor-all.sh                    # all of them
lib/verify.sh menus                   # what a third-party reader gets: attach anonymously, run every query
```

Each script starts with a header that `lib/run.sh` and `lib/cron.sh` read:

```
# runner: inline | machine    where it may run
# cpu: 16  # memory: 64G  # disk: 500G     minimum machine size (machine runner)
# mode: once | cron | daemon  # schedule: 0 * * * *
# aws-role: worker | fleet    needs AWS permissions (fleet = may launch more instances)
# timeout: 6h
```

Scripts keep state in `.state/<dataset>/` (locks, working files) but always derive their progress from the
tables themselves (e.g. `max(time)`, existing partitions), so they can be restarted anywhere.

### The writer and the machine

Exactly one ClickHouse server, the writer, holds the collection in read-write mode
(`infra/writer/install.sh` sets it up from `config.env`), with one writable disk per dataset generated by
`lib/writer-disks.sh`. Its own table metadata is local, not in the bucket: a table definition can name
only one disk, and the writer's is credentialed and writable while a reader's must be anonymous and
read-only, so the two renderings cannot be the same file. `lib/publish.sh` writes the reader's one — the
same tables with inline public disks — into the bucket prefix `db/`, from a throwaway `clickhouse-local`
that has that prefix writable. By default it rebuilds that metadata from scratch, so what readers attach
always matches this repository, and it never touches any table's data. (`--incremental` writes only the
definitions that changed.) Run it without dataset names: naming some publishes a database of only those.

All populate/update scripts insert through the writer. Tables are updated by appending, or through a staging
table: a chunk (a month of files, a day of traces) is loaded into a staging table and moved into the target
(`append_from_staging` in `lib/common.sh`), or the whole table is rebuilt in staging and swapped in
(`replace_from_staging`). Tables where rows are superseded (e.g. the current year of a weather dataset) are
ReplacingMergeTree. Mutations work, but they rewrite whole parts, so they are for corrections and not for
regular updates. Tables have no partition key.

Schema changes that need the table recreated keep its UUID, which is fixed in this repository, so readers keep
working. Because of that, `DROP TABLE` must be `DROP TABLE ... SYNC`: an Atomic database holds a dropped table's
UUID for `database_atomic_delay_before_drop_table_sec` (eight minutes by default), and recreating it before then
fails with "Mapping for table with UUID=... already exists".

Moving or replacing a partition usually copies no data, since the writer's disks have hard links enabled, but it makes a
request per file of every part, one after another. The cost is therefore (number of parts x files per part), not
bytes: swapping in the 161 parts of `h01_objects` took 9,582 requests and 55 minutes, and sent 7 MB.
`append_from_staging` and `replace_from_staging` call `compact_staging` first, which merges the staging table when
it has more than 32 parts. In general, a load is fast when it produces few, large parts, and slow when it produces
many small ones, whatever its size.

The shared machine is an EC2 instance managed by `lib/ec2.sh`: created from the Ubuntu AMI with the IAM role,
security group and cloud-init in `infra/aws/`, resized when a script needs more, reached through AWS Systems
Manager (no SSH). It hosts the writer and the cron schedule. `lib/ec2.sh push-config` stores `config.env` in
SSM Parameter Store, from where the machine and fleet instances fetch it.

All ClickHouse server configuration in this repository is YAML, installed as drop-in files under
`/etc/clickhouse-server/config.d/` and `users.d/`.

Two settings there are not optional on R2. `strict_upload_part_size` on the disk (and the matching
`s3_strict_upload_part_size` in the profile, for the scripts that write objects with `s3()`) is required
because R2 rejects a multipart upload whose parts are not all exactly the same size, with
`400 InvalidPart` — without it every merge and every insert larger than 32 MiB fails. `async_insert: 0`
keeps inserts synchronous: the scripts batch their own writes, and the async queue only turns them into
small parts and adds a 120-second wait timeout.

## Credentials

Most datasets need none. The keys that some sources require or that raise their limits (GitHub, NASA Earthdata,
the Senate's lobbying API, USPTO) are described in [`config.env.example`](config.env.example). Two datasets,
`crux` and `rum_archive`, read Google BigQuery, and
[docs/bigquery-credentials.md](docs/bigquery-credentials.md) has the gcloud commands that produce
the credentials and the variables to set in `config.env`:

| variable | what it is |
|---|---|
| `BQ_SA_KEY_FILE` | path to the service-account JSON |
| `BQ_BILLING_PROJECT` | the project extract jobs run in |
| `GCS_STAGING_BUCKET` | bucket the exports are staged through, deleted as they are read |
| `GCS_HMAC_ACCESS_KEY_ID`, `GCS_HMAC_SECRET` | HMAC for the S3-compatible GCS endpoint |

`lib/bigquery-credentials.sh` installs them; `--check` verifies each step and names the command
that fixes whatever failed. Use a service account, not an interactive login: the token
of `gcloud auth login` expires within a day.

The one role that is easy to miss is `roles/bigquery.user`. Reading a public table's *data* needs
no role, but an extract is a **job**, and jobs are created in your project.

## Adding a dataset

1. Create `<dataset>/` with `README.md`, one `<table>.sql` per table (use `lib/table-uuid.sh <table>` for the
   UUID; keep `SETTINGS disk = 'datasets'`, and then `lib/refresh-intervals.sh` for
   `refresh_parts_interval`), `queries/`, `populate/run.sh`,
   `monitor/run.sh`, and `update/run.sh` if the source changes.
2. Only MergeTree-family tables (and plain views) belong in the shared database: materialized views,
   dictionaries, queues and refreshable views would run on every reader.
3. Mirror original files to `raw/<dataset>/` when the source is not durable.
4. Do not partition. Parts never merge across a partition boundary, so partitioning a big table multiplies
   its parts and objects for years: a partition per month left `openintel_fdns` with 30,000 parts for the
   first 1% of its data. The sort key is what makes queries fast; put the column you would have partitioned
   on at the front of it.
5. If a loader needs to undo a half-finished insert, `drop_parts_of` removes that insert's parts by name. That
   fails for an insert of more than a few minutes, because the parts it committed first have already been merged
   with others. Load such a unit into a staging table of its own, where failure is undone by dropping it, and
   move only a complete unit into the table readers see (`create_staging` and `append_from_staging`).
6. Run `lib/run.sh <dataset> populate` and `monitor`, then publish with `lib/publish.sh`. If a table has a text
   index, update the list in this README with `lib/list-text-indexes.sh`.
7. Add the dataset to `site/tags.tsv`, which the website needs to list it. If it has an update script, add it to
   `DATASETS_CRON_DATASETS` in the machine's `config.env` and run `lib/cron.sh install`, but only once it is
   populated: an update of an empty dataset starts a backfill.

To throw a whole dataset away, [lib/bulk-delete.py](lib/bulk-delete.py) deletes its prefix through the bucket's
bulk API, at about 2,200 objects a second.

## License

The contents of this repository (scripts, table definitions, queries, documentation) are licensed under the
[Creative Commons Attribution-NonCommercial-ShareAlike 4.0 International](LICENSE) license (CC BY-NC-SA 4.0),
the same as [adsb.exposed](https://github.com/ClickHouse/adsb.exposed). The data itself belongs to its
original publishers and is redistributed under each dataset's own license, stated in its README.

## Sources

The initial collection comes from the ClickHouse [example datasets](https://clickhouse.com/docs/getting-started/example-datasets),
and the datasets behind [adsb.exposed](https://adsb.exposed/) ([source](https://github.com/ClickHouse/adsb.exposed)). Licenses are
per dataset; see each README.
