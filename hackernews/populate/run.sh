#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 48h
# 1. Bulk-loads the historical snapshot (items up to ~2021) from the ClickHouse documentation bucket.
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

if [ "$(table_rows hackernews)" = 0 ]; then
    log "bulk loading the historical snapshot"
    ch_query "INSERT INTO \`$DB\`.hackernews
        SELECT now(), id, deleted, type, by, time, text, dead, parent, poll, kids, url, score, title, parts, descendants
        FROM s3('https://datasets-documentation.s3.eu-west-3.amazonaws.com/hackernews/hacknernews.parquet', NOSIGN, 'Parquet',
            'id UInt32, deleted UInt8, type String, by String, time DateTime, text String, dead UInt8, parent UInt32, poll UInt32, kids Array(UInt32), url String, score Int32, title String, parts Array(UInt32), descendants Int32')
        WHERE type IN ('story', 'comment', 'poll', 'pollopt', 'job')
        SETTINGS max_insert_threads = 8"
    ch_query "INSERT INTO \`$DB\`.hackernews_parent_links (update_time, id, parent) SELECT update_time, id, parent FROM \`$DB\`.hackernews"
    log "snapshot loaded: $(table_rows hackernews) rows"
fi

BATCH=1000
maxitem="$(curl -fsS "$API/maxitem.json")"
from="$(ch_query "SELECT max(id) + 1 FROM \`$DB\`.hackernews")"
log "fetching items $from .. $maxitem from the API"
while [ "$from" -le "$maxitem" ]; do
    to=$(( from + BATCH - 1 )); [ "$to" -le "$maxitem" ] || to="$maxitem"
    ids="$(seq -s, "$from" "$to")"
    ch_query "INSERT INTO \`$DB\`.hackernews SELECT $ITEM_SELECT FROM url('$API/item/{$ids}.json', JSONEachRow, '$ITEM_STRUCT') WHERE id > 0 SETTINGS $API_SETTINGS" \
        || { warn "batch $from..$to failed; retrying in 30s"; sleep 30; continue; }
    ch_query "INSERT INTO \`$DB\`.hackernews_parent_links (id, parent) SELECT id, parent FROM \`$DB\`.hackernews WHERE id BETWEEN $from AND $to"
    [ $(( from % 100000 )) -ge $BATCH ] || log "at id $from ($(table_rows hackernews) rows)"
    from=$(( to + 1 ))
done

log "reloading the parents dictionary and recomputing root_id"
ch_query "SYSTEM RELOAD DICTIONARY \`$DB\`.hackernews_parents"
s="$(create_staging hackernews)"
ch_query "INSERT INTO \`$DB\`.\`$s\` (update_time, id, deleted, type, by, time, text, dead, parent, poll, kids, url, score, title, parts, descendants)
    SELECT update_time, id, deleted, type, by, time, text, dead, parent, poll, kids, url, score, title, parts, descendants FROM \`$DB\`.hackernews FINAL
    SETTINGS max_insert_threads = 8"
replace_from_staging hackernews "$s"
log "done: $(table_rows hackernews) items"
