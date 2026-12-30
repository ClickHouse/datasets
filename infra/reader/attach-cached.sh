#!/usr/bin/env bash
# Attaches the published database with a local filesystem cache in front of the bucket, or refreshes
# it after a publish. For a long-running server that serves the datasets to many people, such as
# play.clickhouse.com. Run it on the server itself, as root or as the user of ClickHouse:
#
#   attach-cached.sh             attach, or re-attach if the published definitions have changed
#   attach-cached.sh --force     re-attach even if they have not, and even if queries keep running
#   attach-cached.sh --check     report whether they have, and change nothing
#
#   ssh -p 222 ubuntu@<host> 'sudo bash -s' < infra/reader/attach-cached.sh
#
# Every published table carries its own S3 disk in its definition, so a cache cannot be put in front of
# them from outside. This makes a local copy of the definitions, in which each disk is wrapped as
# disk(type = 'cache', cache_name = 'datasets_cache', disk = <the published disk>), and attaches the
# database from the copy. The disks all name the same cache, so they share one directory and one limit.
#
# The server configuration has to define that cache, as a named collection, and to allow a disk over the
# local copy (METADATA_DIR). ClickHouse applies both without a restart:
#
#   custom_local_disks_base_directory: /var/lib/clickhouse/datasets_metadata/
#   custom_cached_disks_base_directory: /var/lib/clickhouse/filesystem_caches/
#   named_collections:
#     datasets_cache:
#       path: datasets
#       max_size: 1Ti
#       load_metadata_asynchronously: 1
#
# Only the data is cached. The cache is keyed by the path of an object alone, so an object that is
# rewritten in place would be served stale. The files of a part never are, and ClickHouse reads the path
# map of the bucket past the cache, so new parts appear as they do without it. The definitions under
# db/ are rewritten by every publish, which is why they are fetched by this script and not cached.
#
# New rows need nothing. A publish that adds a table or changes a definition needs this script again.
# The re-attach waits for a moment with no running query. One that starts just then still holds it up, and
# until it finishes other queries fail with UNKNOWN_TABLE.
#
# Afterwards every table is cold again: prewarm.sh loads them all, so that visitors do not wait for it.
set -euo pipefail

CLICKHOUSE="${CLICKHOUSE:-clickhouse}"
CLIENT_ARGS="${CLIENT_ARGS:-}"            # e.g. "--port 9100 --user default"
METADATA_DIR="${METADATA_DIR:-/var/lib/clickhouse/datasets_metadata}"
CACHE_NAME="${CACHE_NAME:-datasets_cache}"
SOURCE_URL="${SOURCE_URL:-https://data.clickhouse.com/public-datasets/db}"
WAIT="${WAIT:-300}"                       # seconds to wait for running queries
DB=datasets
DB_UUID=e053c139-f7b8-4c82-acb7-6b259c5b19e8

mode="${1:-}"
case "$mode" in ""|--force|--check) ;; *) echo "usage: attach-cached.sh [--force|--check]" >&2; exit 1 ;; esac

# stdin is closed: with `bash -s` it is this script, and a client would read the rest of it.
client() { "$CLICKHOUSE" client $CLIENT_ARGS "$@" < /dev/null; }

METADATA_DIR="${METADATA_DIR%/}"
new="$METADATA_DIR.new"
sub="store/${DB_UUID:0:3}/$DB_UUID"
rm -rf "$new"; mkdir -p "$new/$sub"
trap 'rm -rf "$new"' EXIT

"$CLICKHOUSE" local --query "SELECT _file AS name, raw_blob AS sql
    FROM s3('$SOURCE_URL/*/*.sql', NOSIGN, 'RawBLOB') FORMAT JSONEachRow" < /dev/null > "$new/definitions.json"

python3 -I - "$new" "$new/$sub" "$CACHE_NAME" <<'PY'
import json, os, re, sys
new, out, cache = sys.argv[1:]
names = set()
for line in open(new + '/definitions.json'):
    row = json.loads(line)
    name, sql = row['name'], row['sql']
    if '/' in name or name in names:
        sys.exit('unexpected or repeated definition: ' + name)
    names.add(name)
    sql, wrapped = re.subn(r"disk = (disk\(type = 's3_plain_rewritable'[^()]*\))",
                           lambda m: "disk = disk(type = 'cache', cache_name = '%s', disk = %s)" % (cache, m[1]), sql)
    # A dictionary has no disk. A table whose disk was not recognised would silently go uncached.
    if wrapped != 1 and not sql.startswith('CREATE DICTIONARY'):
        sys.exit('no disk to wrap in ' + name)
    with open(os.path.join(out, name), 'w') as f:
        f.write(sql)
os.remove(new + '/definitions.json')
# A full publish clears db/ and writes it again, so in the middle of one most tables are missing.
if 'site_datasets.sql' not in names:
    sys.exit('site_datasets is not published: is a publish running?')
PY

count() { { find "$1" -name '*.sql' 2>/dev/null || true; } | wc -l; }
n_new="$(count "$new")"; n_old="$(count "$METADATA_DIR")"
if [ "$mode" != --force ] && [ $((n_new * 10)) -lt $((n_old * 9)) ]; then
    echo "only $n_new definitions are published and $n_old are attached: is a publish running? (--force to accept)" >&2
    exit 1
fi

attached="$(client --query "SELECT count() FROM system.databases WHERE name = '$DB'")"
if diff -rq "$new" "$METADATA_DIR" > /dev/null 2>&1; then changed=0; else changed=1; fi
if [ "$mode" = --check ]; then
    echo "published: $n_new, local copy: $n_old, changed: $changed, attached: $attached"; exit 0
fi
if [ "$attached" = 1 ] && [ "$changed" = 0 ] && [ "$mode" != --force ]; then
    echo "$DB is attached and up to date: $n_new tables"; exit 0
fi

deadline=$((SECONDS + WAIT))
# retry <query> <what is wrong if it never succeeds>
retry() {
    local error
    until error="$(client --query "$1" 2>&1)"; do
        # Only a running query is worth waiting for: DATABASE_NOT_EMPTY from DETACH, and "still used by
        # some query" from ATTACH. Anything else, such as a missing setting, will not go away.
        if ! grep -qE 'DATABASE_NOT_EMPTY|still (in use|used)' <<<"$error" || [ $SECONDS -ge $deadline ]; then
            printf '%s\n%s\n' "$error" "$2" >&2; exit 1
        fi
        sleep 1
    done
}

chmod -R a+rX "$new"

# Wait for a moment with no query running before the DETACH, not after it: from the first DETACH until the
# last running query ends, everybody else gets UNKNOWN_TABLE. On 2026-12-29 one query of 291 seconds made
# 260 others fail. Any query counts, because it can reach the database through an alias; only `STREAM`
# queries, which never end, do not. Without such a moment nothing is changed.
running="SELECT count() FROM system.processes WHERE is_initial_query AND query_kind = 'Select'
         AND query_id != queryID() AND NOT match(query, '(?i)\\\\sSTREAM\\\\b')"
quiet=$((SECONDS + WAIT))
until [ "$(client --query "$running")" = 0 ]; do
    if [ $SECONDS -ge $quiet ]; then
        [ "$mode" = --force ] && break
        echo "queries kept running for $WAIT seconds; nothing was changed. Run this again, or with --force" >&2; exit 1
    fi
    sleep 0.2
done
deadline=$((SECONDS + WAIT))
# DETACH fails while a query is running on any of the tables, and by then it has detached the others:
# giving up there would leave most of the collection missing. Queries cannot start on a table that is
# gone, so it succeeds as soon as the running ones end.
retry "DETACH DATABASE IF EXISTS $DB" "$DB may be PARTLY DETACHED. Run this again."
old="$METADATA_DIR.old"; rm -rf "$old"
[ ! -e "$METADATA_DIR" ] || mv "$METADATA_DIR" "$old"
mv "$new" "$METADATA_DIR"

# `readonly` is required and not a precaution: ClickHouse attaches a database whose tables it has not
# seen before only from a read-only disk, and a disk of type `local` cannot be one.
attach="ATTACH DATABASE $DB UUID '$DB_UUID' ENGINE = Atomic
    SETTINGS disk = disk(type = 'object_storage', object_storage_type = 'local', metadata_type = 'plain',
                         path = '$METADATA_DIR/', readonly = true), lazy_load_tables = true"
retry "$attach" "$DB is NOT attached. The previous definitions are in $old"
rm -rf "$old"
echo "attached $DB with the cache $CACHE_NAME: $(client --query "SELECT count() FROM system.tables WHERE database = '$DB'") tables"
