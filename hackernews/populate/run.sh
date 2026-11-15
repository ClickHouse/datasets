#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 48h
# 1. Bulk-copies the history from the attachable table ClickHouse publishes for it.
# 2. Fetches every newer item from the official Firebase API in batches of 1000 ids (resumable: continues
#    from max(id) in the table). The live updater (update/run.sh) then keeps the table current.
# 3. Recomputes root_id for everything through the (now complete) hierarchical dictionary: items loaded in bulk
#    could not see their parents in the dictionary at insert time.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
ensure_prereqs clickhouse curl
create_tables

API="https://hacker-news.firebaseio.com/v0"
ITEM_STRUCT="id UInt32, deleted UInt8, type String, by String, time DateTime, text String, dead UInt8, parent UInt32, poll UInt32, kids Array(UInt32), url String, score Int32, title String, parts Array(UInt32), descendants Int32"
ITEM_SELECT="now() AS update_time, id, deleted, CAST(if(type = '', 'story', type), 'Enum8(''story'' = 1, ''comment'' = 2, ''poll'' = 3, ''pollopt'' = 4, ''job'' = 5)') AS type, by, time, text, dead, parent, poll, kids, url, score, title, parts, descendants"
API_SETTINGS="input_format_skip_unknown_fields = 1, input_format_allow_errors_ratio = 1, input_format_allow_errors_num = 1000000, http_skip_not_found_url_for_globs = 1, http_make_head_request = 0, engine_url_skip_empty_files = 1, http_max_tries = 10, max_download_threads = 1, max_threads = 64, optimize_trivial_insert_select = 0"

# The history comes from the table ClickHouse publishes for exactly this purpose, announced in
# ClickHouse/ClickHouse#29693: a ReplacingMergeTree on a public read-only s3_plain_rewritable
# disk, which is attached here rather than copied as files. It held 46,217,818 items up to
# id 50,280,843 on 2026-11-15, and it is the same shape as our own table down to the version
# column, so the copy is a plain SELECT.
#
# Attached inside a throwaway clickhouse-local and piped in as Native, not attached on the
# writer: a foreign table sitting in `datasets` would show up in SHOW TABLES, in the monitors
# and in anything that walks the database, and it is not ours to publish.
#
# max_suspicious_broken_parts, because the source is live. Its own writer merges while we are
# listing it, so parts named in the listing are gone by the time they are opened and the load
# stops at the hundredth with `TOO_MANY_UNEXPECTED_DATA_PARTS` - 3,244 of them on the first
# attempt here. Their rows are in the merged parts that replaced them, which the same listing
# also names; the count is checked against the source afterwards rather than assumed.
HN_HISTORY_DDL="CREATE TABLE IF NOT EXISTS hackernews_history UUID '259cf9f0-0c4f-451d-9029-7de661f9a085'
(
    update_time DateTime DEFAULT now(), id UInt32, deleted UInt8,
    type Enum8('story' = 1, 'comment' = 2, 'poll' = 3, 'pollopt' = 4, 'job' = 5),
    by LowCardinality(String), time DateTime, text String, dead UInt8,
    parent UInt32, poll UInt32, kids Array(UInt32), url String,
    score Int32, title String, parts Array(UInt32), descendants Int32
)
ENGINE = ReplacingMergeTree(update_time)
ORDER BY id
SETTINGS refresh_parts_interval = 60,
         max_suspicious_broken_parts = 1000000,
         max_suspicious_broken_parts_bytes = 1000000000000,
         disk = disk(readonly = true, type = 's3_plain_rewritable',
                     endpoint = 'https://clicklake-test-2.s3.eu-central-1.amazonaws.com/',
                     use_environment_credentials = false);"
HN_COLUMNS="update_time, id, deleted, type, by, time, text, dead, parent, poll, kids, url, score, title, parts, descendants"

# root_id is always named by this loader, never left to the column's DEFAULT.
#
# The DEFAULT resolves the parent chain through the `hackernews_parents` dictionary, which is
# right for a reader - their ClickHouse has a password-less `default` and the dictionary's
# CLICKHOUSE source connects to it. Ours does not: this writer has a password on `default`, the
# dictionary has nowhere to put one that would not end up in a published definition and in
# system.query_log, and it sits in system.dictionaries as FAILED with
# `Authentication failed`. Every insert that omitted root_id therefore died, which is why this
# dataset had never been loaded. A story is its own root; a comment's is computed in one pass
# at the end, when every ancestor is present.
HN_ROOT_PLACEHOLDER="if(parent = 0, id, 0) AS root_id"

# hn_history <sql> - run a statement against the attached history table.
hn_history() { printf '%s\n%s\n' "$HN_HISTORY_DDL" "$1" | clickhouse local --path "$WORK_DIR/history-db" --multiquery; }

if [ "$(table_rows hackernews)" = 0 ]; then
    rm -rf "$WORK_DIR/history-db"
    want="$(hn_history "SELECT count() FROM hackernews_history FORMAT TSV")"
    log "copying $(printf "%'d" "${want:-0}") items from the published history table"
    hn_history "SELECT $HN_COLUMNS, $HN_ROOT_PLACEHOLDER FROM hackernews_history FORMAT Native" \
        | ch --query "INSERT INTO \`$DB\`.hackernews ($HN_COLUMNS, root_id) FORMAT Native" \
        || die "the history copy failed"
    got="$(table_rows hackernews)"
    # The source is being written to while it is read, so a few rows either way is the live
    # feed rather than a fault; a shortfall worth noticing is one the API crawl below cannot
    # make up, and it would be in the millions.
    [ "$got" -ge $(( want - want / 1000 )) ] \
        || die "copied $got of $want items - more than a tenth of a per cent short"
    log "history copied: $(printf "%'d" "$got") items"
    ch_query "INSERT INTO \`$DB\`.hackernews_parent_links (update_time, id, parent) SELECT update_time, id, parent FROM \`$DB\`.hackernews"
    rm -rf "$WORK_DIR/history-db"
fi

BATCH=1000
maxitem="$(curl -fsS "$API/maxitem.json")"
from="$(ch_query "SELECT max(id) + 1 FROM \`$DB\`.hackernews")"
log "fetching items $from .. $maxitem from the API"
while [ "$from" -le "$maxitem" ]; do
    to=$(( from + BATCH - 1 )); [ "$to" -le "$maxitem" ] || to="$maxitem"
    ids="$(seq -s, "$from" "$to")"
    ch_query "INSERT INTO \`$DB\`.hackernews ($HN_COLUMNS, root_id) SELECT $ITEM_SELECT, $HN_ROOT_PLACEHOLDER FROM url('$API/item/{$ids}.json', JSONEachRow, '$ITEM_STRUCT') WHERE id > 0 SETTINGS $API_SETTINGS" \
        || { warn "batch $from..$to failed; retrying in 30s"; sleep 30; continue; }
    ch_query "INSERT INTO \`$DB\`.hackernews_parent_links (id, parent) SELECT id, parent FROM \`$DB\`.hackernews WHERE id BETWEEN $from AND $to"
    [ $(( from % 100000 )) -ge $BATCH ] || log "at id $from ($(table_rows hackernews) rows)"
    from=$(( to + 1 ))
done

# root_id, in one pass, in clickhouse-local.
#
# The same hierarchy the column's DEFAULT describes - the topmost ancestor of the parent chain -
# but resolved against a dictionary built from a file instead of from a table over the network.
# clickhouse-local needs no credentials to read a file, which is the whole point: the published
# `hackernews_parents` dictionary cannot load on this writer (see above) and there is nowhere to
# put a password that is not a published definition or a line in system.query_log.
log "resolving root_id for $(printf "%'d" "$(table_rows hackernews)") items"
ch_query "SELECT id, parent FROM \`$DB\`.hackernews FINAL FORMAT TSV" > "$WORK_DIR/parents.tsv" \
    || die "could not dump the parent links"
ch_query "DROP TABLE IF EXISTS \`$DB\`.hackernews_roots_tmp"
# Local disk, not the dataset's: this is scratch for one run and never published.
ch_query "CREATE TABLE \`$DB\`.hackernews_roots_tmp (id UInt32, root_id UInt32) ENGINE = MergeTree ORDER BY id"
rm -rf "$WORK_DIR/roots-db"
{
    printf "CREATE DICTIONARY parents (id UInt64, parent UInt64 HIERARCHICAL) PRIMARY KEY id
            SOURCE(FILE(path '%s/parents.tsv' format 'TSV')) LAYOUT(HASHED()) LIFETIME(0);\n" "$WORK_DIR"
    printf "SELECT c1 AS id,
                   if(c2 = 0, c1, arrayConcat([c2], dictGetHierarchy('parents', c2))[-1]) AS root_id
            FROM file('%s/parents.tsv', TSV, 'c1 UInt64, c2 UInt64') FORMAT Native;\n" "$WORK_DIR"
} | clickhouse local --path "$WORK_DIR/roots-db" --multiquery \
  | ch --query "INSERT INTO \`$DB\`.hackernews_roots_tmp FORMAT Native" \
  || die "resolving root_id failed"
rm -rf "$WORK_DIR/roots-db" "$WORK_DIR/parents.tsv"

s="$(create_staging hackernews)"
ch_query "INSERT INTO \`$DB\`.\`$s\` ($HN_COLUMNS, root_id)
    SELECT h.update_time, h.id, h.deleted, h.type, h.by, h.time, h.text, h.dead, h.parent, h.poll,
           h.kids, h.url, h.score, h.title, h.parts, h.descendants,
           ifNull(r.root_id, if(h.parent = 0, h.id, h.parent)) AS root_id
    FROM \`$DB\`.hackernews AS h FINAL
    LEFT JOIN \`$DB\`.hackernews_roots_tmp AS r ON r.id = h.id
    SETTINGS max_insert_threads = 8, join_algorithm = 'parallel_hash'" \
    || die "the root_id rebuild failed"
replace_from_staging hackernews "$s"
ch_query "DROP TABLE IF EXISTS \`$DB\`.hackernews_roots_tmp"
log "done: $(printf "%'d" "$(table_rows hackernews)") items"
