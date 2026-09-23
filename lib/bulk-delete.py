#!/usr/bin/env python3
"""Delete a bucket prefix with DeleteObjects, a thousand keys a call, several calls at once.

    lib/bulk-delete.py <endpoint> <bucket> <prefix> [workers]
    R2_ACCESS_KEY_ID=... R2_SECRET_ACCESS_KEY=... lib/bulk-delete.py "$R2_ENDPOINT" "$R2_BUCKET" data/<dataset>/

For when a dataset has to be thrown away and rebuilt. ClickHouse deletes objects one at a time while
holding the metadata lock of the disk, which serialises everything else on that disk behind it:
dropping one 58-part table took four hours and twenty minutes, and a dataset of 657,000 objects was
still going after a day. The same deletion through the bucket's own bulk API runs at about 2,200
objects a second - 545,000 of them in three and a half minutes.

Use it only on a prefix whose tables are going away, and afterwards make ClickHouse forget what it
thinks is there: SYSTEM DROP DISK METADATA CACHE '<disk>', then restart the server, then DROP and
recreate the tables. A drop against an already-empty disk takes a second.
"""
import os, sys, threading, queue, time
import boto3
from botocore.config import Config

endpoint, bucket, prefix = sys.argv[1], sys.argv[2], sys.argv[3]
workers = int(sys.argv[4]) if len(sys.argv) > 4 else 12

session = boto3.session.Session(
    aws_access_key_id=os.environ["R2_ACCESS_KEY_ID"],
    aws_secret_access_key=os.environ["R2_SECRET_ACCESS_KEY"],
    region_name="auto")
cfg = Config(max_pool_connections=workers * 2, retries={"max_attempts": 10, "mode": "standard"})
s3 = session.client("s3", endpoint_url=endpoint, config=cfg)

batches, deleted, done = queue.Queue(maxsize=200), [0], [False]
lock = threading.Lock()

def worker():
    client = session.client("s3", endpoint_url=endpoint, config=cfg)
    while True:
        batch = batches.get()
        if batch is None:
            batches.task_done(); return
        for attempt in range(5):
            try:
                client.delete_objects(Bucket=bucket, Delete={"Objects": batch, "Quiet": True})
                break
            except Exception as e:
                if attempt == 4: print("failed batch:", e, file=sys.stderr, flush=True)
                time.sleep(2 ** attempt)
        with lock:
            deleted[0] += len(batch)
        batches.task_done()

threads = [threading.Thread(target=worker, daemon=True) for _ in range(workers)]
for t in threads: t.start()

def progress():
    start = time.time()
    while not done[0]:
        time.sleep(30)
        n = deleted[0]
        print(f"{time.strftime('%H:%M:%S')} deleted {n} ({n / max(1, time.time() - start):.0f}/s)", flush=True)
threading.Thread(target=progress, daemon=True).start()

batch = []
for page in s3.get_paginator("list_objects_v2").paginate(Bucket=bucket, Prefix=prefix):
    for obj in page.get("Contents", []):
        batch.append({"Key": obj["Key"]})
        if len(batch) == 1000:
            batches.put(batch); batch = []
if batch: batches.put(batch)
batches.join()
for _ in threads: batches.put(None)
done[0] = True
print(f"{time.strftime('%H:%M:%S')} deleted {deleted[0]} objects under {prefix}", flush=True)
