#!/usr/bin/env python3
"""Read one shard of a deps.dev BigQuery table and write it to stdout as an Arrow IPC stream.

The BigQuery Storage Read API rather than `bq query`: measured on this machine, one stream of it
reads 1,528,171 rows/s against `bq query --format=csv`'s 6,906, and it bills at $1.10/TB rather
than $6.25/TB. See docs/task-bigquery-storage-read-api.md.

A shard is (table, row_restriction). The session is created once and its streams are read
concurrently into one ordered output; a shard is small enough that losing one to an error costs
minutes, which matters because a read session cannot be resumed - only recreated.

Columns are flattened and renamed here rather than in SQL: BigQuery's `Dependency` RECORD becomes
`dep_system`, `dep_name`, `dep_version`, so the Arrow stream matches the ClickHouse table by name
and `INSERT ... FORMAT ArrowStream` needs no projection.
"""
import argparse, os, sys, threading, queue
import pyarrow as pa
from google.cloud import bigquery_storage_v1 as bqs
from google.cloud.bigquery_storage_v1 import types
from google.oauth2 import service_account

TABLE_ROOT = "projects/bigquery-public-data/datasets/deps_dev_v1/tables/"


def credentials():
    # The repo's BQ_SA_KEY_FILE is root-readable only; gcloud keeps an identical service-account
    # key for the same account that this user can read.
    for p in (os.environ.get("DEPS_DEV_KEY_FILE"), os.environ.get("BQ_SA_KEY_FILE")):
        if p and os.access(p, os.R_OK):
            return service_account.Credentials.from_service_account_file(
                p, scopes=["https://www.googleapis.com/auth/cloud-platform"])
    raise SystemExit("no readable service account key (DEPS_DEV_KEY_FILE or BQ_SA_KEY_FILE)")


def rename(batch, mapping):
    """Flatten struct columns and rename to the ClickHouse column names."""
    flat = pa.Table.from_batches([batch]).flatten()
    cols, names = [], []
    for src, dst in mapping:
        cols.append(flat.column(src))
        names.append(dst)
    return pa.Table.from_arrays([c.combine_chunks() for c in cols], names=names)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--table", required=True)
    ap.add_argument("--restriction", default="")
    ap.add_argument("--map", required=True,
                    help="comma separated bigquery_field=clickhouse_column, dots for nesting")
    ap.add_argument("--streams", type=int, default=int(os.environ.get("DEPS_DEV_STREAMS", "16")))
    a = ap.parse_args()

    mapping = [tuple(p.split("=", 1)) for p in a.map.split(",")]
    # selected_fields takes the TOP-LEVEL name; a struct is selected whole.
    selected = sorted({src.split(".")[0] for src, _ in mapping})

    creds = credentials()
    client = bqs.BigQueryReadClient(credentials=creds)
    opts = {"selected_fields": selected}
    if a.restriction:
        opts["row_restriction"] = a.restriction
    session = client.create_read_session(
        parent="projects/" + os.environ["BQ_BILLING_PROJECT"],
        read_session=types.ReadSession(
            table=TABLE_ROOT + a.table,
            data_format=types.DataFormat.ARROW,
            read_options=types.ReadSession.TableReadOptions(**opts)),
        max_stream_count=a.streams)
    print("%s: %d stream(s), %d MB to scan" %
          (a.table, len(session.streams), session.estimated_total_bytes_scanned // 1000000),
          file=sys.stderr, flush=True)
    if not session.streams:
        # An empty table or a restriction that matches nothing. The caller checks the row count
        # against BigQuery, so say so loudly rather than writing an empty stream in silence.
        print("%s: the read session returned no streams" % a.table, file=sys.stderr)
        return 2

    q, rows, err = queue.Queue(maxsize=4 * a.streams), 0, []

    def read(name):
        try:
            for page in bqs.BigQueryReadClient(credentials=creds).read_rows(name).rows().pages:
                q.put(page.to_arrow())
        except Exception as e:                       # noqa: BLE001 - reported, not swallowed
            err.append("%s: %s" % (name.rsplit("/", 1)[-1], e))
        finally:
            q.put(None)

    threads = [threading.Thread(target=read, args=(s.name,), daemon=True)
               for s in session.streams]
    for t in threads:
        t.start()

    writer, live = None, len(threads)
    out = pa.output_stream(sys.stdout.buffer)
    while live:
        item = q.get()
        if item is None:
            live -= 1
            continue
        tbl = rename(item, mapping)
        if writer is None:
            writer = pa.ipc.new_stream(out, tbl.schema)
        writer.write_table(tbl)
        rows += tbl.num_rows
    for t in threads:
        t.join()
    if writer is not None:
        writer.close()

    if err:
        print("%s: %d stream(s) failed: %s" % (a.table, len(err), "; ".join(err[:3])),
              file=sys.stderr)
        return 1
    print("%s: %d rows" % (a.table, rows), file=sys.stderr)
    return 0


if __name__ == "__main__":
    sys.exit(main())
