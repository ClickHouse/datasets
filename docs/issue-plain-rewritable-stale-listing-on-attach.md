# A re-attached table loads parts from a `plain_rewritable` listing that nothing refreshes

An issue description, ready to hand over. Observed on ClickHouse 26.11.1.705 (official build,
aarch64) on a read-only reader of Cloudflare R2, and reproduced on the same build against
`local_blob_storage` with the script below. Related to
[issue-inline-disk-dedup.md](issue-inline-disk-dedup.md): the deduplication of inline disks is what
makes the disk object, and its listing, outlive the table.

## Summary

On a `plain_rewritable` disk written by another server, a reader learns about new and removed parts
only through each **loaded** table's `MergeTreeData::refreshDataParts` task, which re-reads the
disk's metadata every `refresh_parts_interval`. There is no refresh at the disk level.

`DETACH TABLE` / `DETACH DATABASE` destroys the table object and its refresh task, but **not the
disk object**: the disk is registered server-wide (for an inline `disk(...)`, under a deterministic
`__tmp_internal_<hash>` name), and the table re-attaches to the same object. `ATTACH` then loads the
part set from that disk's in-memory directory map **as it was when the last refresh ran**, without
re-reading storage.

Meanwhile the writer has merged and deleted parts. What happens next depends only on how far the
writer has moved:

- **Small drift: wrong results until the next refresh.** The missing parts are marked broken and
  dropped, the new ones are not seen, and the table answers from whatever is left. In the repro below
  it returns **0 rows** for a table with 70 until the next refresh tick.
- **Large drift: permanently broken.** Once the vanished parts exceed `max_suspicious_broken_parts`
  (100) or `max_suspicious_broken_parts_bytes` (1 GiB), the load throws `TOO_MANY_UNEXPECTED_DATA_PARTS`.
  The table never loads, so its refresh task never starts, so the listing is never corrected. With
  `lazy_load_tables` every query fails; without it the `ATTACH` fails. Retrying changes nothing.

The only ways out are `SYSTEM DROP DISK METADATA CACHE '<generated disk name>'` followed by a
re-attach, or restarting the server. For an inline disk you first have to find the generated name in
`system.disks` by path.

## What was observed

We publish ~600 tables over ~160 `plain_rewritable` prefixes. A writer loads them, and a separate
read-only server attaches all of them as one Atomic database with `lazy_load_tables = true`, every
table carrying an inline anonymous `disk(type = 's3_plain_rewritable', readonly = true, ...)`.

On 2026-11-07 at 16:37 the reader's database was detached and re-attached to pick up new tables.
Its log shows background refreshes (`{BgSchPool::...}` re-reading `__meta/snapshot.bin`) for every
prefix up to 16:25 that day, and none after. The writer kept loading and merging. Four days later
every table the writer had touched failed on first access:

```
Code: 231. DB::Exception: Suspiciously big size (65 parts, 89.29 GiB in total) of all broken parts
to remove while maximum allowed broken parts size is 1.00 GiB. (TOO_MANY_UNEXPECTED_DATA_PARTS)
```

and the same for others: 339 parts on one table, 1,476 on another. Each "broken" part was one the
writer had legitimately merged away and removed, so the load hit 404s on its files:

```
Part data/wikistat/store/df3/df35ed72-.../all_1835_1835_1/ is broken and needs manual correction.
Reason: Code: 499. DB::Exception: The specified key does not exist. ... while reading key:
data/wikistat/tehroisqbslqimtertgyijesrezyfgta/columns.txt
```

The writer's `system.part_log` dates the reader's part set exactly: `all_1843_1851_4` was created
2026-11-07 13:09 and `all_1852_1861_3` removed 2026-11-08 18:33, so the listing the reader loaded
from was the one captured just before the re-attach. The writer had 17 active parts and the reader
was trying to load 65 that no longer existed. `__meta/snapshot.bin` on the bucket was current, so
the stale state was entirely in the reader's memory.

`system.background_schedule_pool` on the reader confirms the mechanism: the only plain_rewritable
related tasks are `MergeTreeData::refreshDataParts`, one per *loaded* table (13 of ~600). Nothing
refreshes a disk on its own.

After `SYSTEM DROP DISK METADATA CACHE` plus `DETACH/ATTACH TABLE` for each of the 223 tables that had
changed, every one loaded and matched the writer's row count. A table that is left attached keeps
refreshing correctly: new parts appeared on the reader within ~90 s with `refresh_parts_interval = 300`.

## Reproduction

Self-contained: a `plain_rewritable` disk on `local_blob_storage`, `clickhouse-local` as the
writer, a throwaway server as the reader. 26.11.1.705.

```bash
set -e
T=$(mktemp -d); cd "$T"; mkdir store reader
U=11111111-2222-3333-4444-555555555555
DISK="disk(type = object_storage, object_storage_type = local_blob_storage, metadata_type = plain_rewritable, path = '$T/store/')"
DISKRO="disk(type = object_storage, object_storage_type = local_blob_storage, metadata_type = plain_rewritable, path = '$T/store/', readonly = true)"
echo "custom_local_disks_base_directory: $T/" > local.yaml
W() { clickhouse local --config-file local.yaml --path "$T/writer" -q "$1" | grep -v '^0$' || true; }
# The writer removes merged-away parts a few seconds later; idle until only one part (plus the table
# directory) is left in storage, which is the state a long-running writer reaches on its own.
W_cleanup() { for i in 1 2 3 4 5; do [ "$(ls store | grep -vc __meta)" -le 2 ] && return; W "SELECT sleep(3); SELECT sleep(3); SELECT sleep(3)"; done; echo "writer did not remove old parts" >&2; exit 1; }

cat > reader/config.yaml <<EOF
logger: {level: information, log: $T/reader/server.log, errorlog: $T/reader/error.log, console: 0}
tcp_port: 19100
http_port: 18223
listen_host: 127.0.0.1
path: $T/reader/data/
tmp_path: $T/reader/tmp/
user_files_path: $T/reader/user_files/
custom_local_disks_base_directory: $T/
users: {default: {password: '', networks: {ip: '127.0.0.1'}, profile: default, quota: default}}
profiles: {default: {}}
quotas: {default: {}}
EOF
R() { clickhouse client --port 19100 -q "$1" 2>&1 | head -2; }

# Writer: three parts.
W "CREATE DATABASE d ENGINE = Atomic;
   CREATE TABLE d.t UUID '$U' (x UInt64) ENGINE = MergeTree ORDER BY x
     SETTINGS disk = $DISK, old_parts_lifetime = 0, cleanup_delay_period = 0, max_cleanup_delay_period = 1;
   INSERT INTO d.t SELECT number FROM numbers(10);
   INSERT INTO d.t SELECT number FROM numbers(10);
   INSERT INTO d.t SELECT number FROM numbers(10)"

# Reader: attach read-only, refresh every 2 s.
setsid clickhouse server --config-file reader/config.yaml >/dev/null 2>&1 &   # own session: SYSTEM SHUTDOWN signals the group
until R 'SELECT 1' | grep -qx 1; do sleep 0.5; done
R "CREATE DATABASE d ENGINE = Atomic"
R "ATTACH TABLE d.t UUID '$U' (x UInt64) ENGINE = MergeTree ORDER BY x
   SETTINGS disk = $DISKRO, refresh_parts_interval = 2"
R "SELECT count() FROM d.t"                      # 30

# 1. While attached, refresh works.
W "INSERT INTO d.t SELECT number FROM numbers(10); OPTIMIZE TABLE d.t FINAL"; W_cleanup
sleep 5; R "SELECT count() FROM d.t"             # 40, correct

# 2. Detach, let the writer merge and delete, re-attach: the reader loads the stale part set.
R "DETACH TABLE d.t"
W "INSERT INTO d.t SELECT number FROM numbers(10); OPTIMIZE TABLE d.t FINAL"; W_cleanup
R "ATTACH TABLE d.t"
R "SELECT count() FROM d.t"                      # 0  - expected 50; the only part it knows was deleted
sleep 5; R "SELECT count() FROM d.t"             # 50 - healed by the refresh task of the loaded table

# 3. The same with the broken-part threshold exceeded. Lowering it to 0 stands in for the 100 parts /
#    1 GiB that a production writer passes in a few days.
R "SYSTEM SHUTDOWN"; sleep 3
echo 'merge_tree: {max_suspicious_broken_parts: 0}' >> reader/config.yaml
setsid clickhouse server --config-file reader/config.yaml >/dev/null 2>&1 &   # own session: SYSTEM SHUTDOWN signals the group
until R 'SELECT 1' | grep -qx 1; do sleep 0.5; done
R "SELECT count() FROM d.t"                      # 50 (fresh process, fresh listing)
R "DETACH TABLE d.t"
W "INSERT INTO d.t SELECT number FROM numbers(10); OPTIMIZE TABLE d.t FINAL"; W_cleanup
R "ATTACH TABLE d.t"                             # Code: 231 TOO_MANY_UNEXPECTED_DATA_PARTS
sleep 60; R "ATTACH TABLE d.t"                   # Code: 231 - never recovers

# The workaround.
D=$(clickhouse client --port 19100 -q "SELECT name FROM system.disks WHERE path LIKE '$T/store/%' LIMIT 1")
R "SYSTEM DROP DISK METADATA CACHE '$D'"
R "ATTACH TABLE d.t"; R "SELECT count() FROM d.t"  # 60
R "SYSTEM SHUTDOWN"
```

Output on 26.11.1.705, every value as commented above:

```
30
40
0                     <- step 2, straight after ATTACH: it loaded all_1_4_1, which the writer had
                         deleted; storage holds all_1_5_2 with 50 rows
50
50
Code: 231. DB::Exception: Suspiciously many (1 parts, 1.03 KiB in total) broken parts to remove
  while maximum allowed broken parts count is 0. ... (TOO_MANY_UNEXPECTED_DATA_PARTS)
Code: 231. ...        <- 60 s later, unchanged
60                    <- after SYSTEM DROP DISK METADATA CACHE
```

and in the reader's log:

```
Part .../store/111/11111111-.../all_1_4_1/ is broken and needs manual correction.
Reason: Code: 107. DB::ErrnoException: Cannot open file ...
Detaching broken part .../all_1_4_1 (size: 1.03 KiB).
```

## Why it is a bug, not a configuration problem

- A read-only `plain_rewritable` disk has no way to know its listing is current except by refreshing
  it, and the only thing that refreshes it is a table that has already loaded. Loading a table is
  exactly the moment a fresh listing is needed, and it is the one moment none is taken.
- On a read-only disk, a part whose files are missing is not data damage on this server: the server
  never wrote it. It is a stale view. Counting it towards `max_suspicious_broken_parts`, a guard
  meant to stop a writer from discarding its own data after a bad upgrade, turns a stale cache into
  a permanent outage.
- The small-drift case returns wrong answers (here, 0 rows) with only an `<Error>` in the server log
  to show for it.
- The workaround needs the disk's generated name, which for an inline disk has to be looked up by
  path in `system.disks`, and `DETACH/ATTACH` alone does not help, which is the first thing anyone
  tries.

## Possible fixes

Any one of these would remove the failure. The first is the smallest.

1. **Refresh before loading.** When a MergeTree table loads its parts (ATTACH, lazy first access,
   server start) from a `plain_rewritable` disk that is read-only, or more generally one whose
   metadata can be changed by another server, refresh the disk's metadata first, or at least when the
   last refresh is older than the table's `refresh_parts_interval`.
2. **Refresh at the disk level.** Give the disk object its own background refresh while any table
   references it, instead of relying on tables. That also stops one table's detach from freezing
   the listing for the others on the same disk.
3. **Treat missing parts on a read-only disk as stale, not broken.** On a read-only disk, exclude
   parts whose objects are missing from the broken-parts thresholds, trigger a refresh, and retry the
   load once. Nothing is being "removed" there anyway.

## Our workaround

After every re-attach of the reader's database, drop the metadata cache of **every** `data/%` disk,
not just of tables known to be new, then `DETACH/ATTACH` each table, or restart the reader process.
