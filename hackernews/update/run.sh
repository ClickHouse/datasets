#!/usr/bin/env bash
# runner: inline
# mode: daemon
# Live updater: polls https://hacker-news.firebaseio.com/v0/updates.json every second; whenever it changes,
# fetches the changed items and profiles and the six front-page lists, appending to hackernews_changes,
# hackernews_parent_links, hackernews (latest versions, root_id resolved through the parent), hackernews_user_changes, hackernews_users
# and hackernews_top.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
ensure_prereqs clickhouse curl jq
create_tables

API="https://hacker-news.firebaseio.com/v0"
ITEM_STRUCT="id UInt32, deleted UInt8, type String, by String, time DateTime, text String, dead UInt8, parent UInt32, poll UInt32, kids Array(UInt32), url String, score Int32, title String, parts Array(UInt32), descendants Int32"
# A LEFT JOIN fills a missing UInt32 with 0, not NULL, so the first version of this - which
# guarded with ifNull() - wrote root_id = 0 for a reply whose parent was itself seconds old and
# not yet in the table. Seven rows in the first ten minutes. The fallback chain is explicit now,
# and it looks one level further up: a reply to a brand-new comment resolves through the
# grandparent, and the last resort is the parent itself, which is never 0 here.
#
# root_id is named rather than left to the column's DEFAULT, which resolves it through the
# `hackernews_parents` dictionary. That dictionary is right for a reader and cannot work here:
# its CLICKHOUSE source authenticates as `default`, this writer has a password on `default`, and
# a password belongs neither in a published definition nor in system.query_log. A new item's
# root is its parent's root, and the parent is already in the table - one primary-key lookup per
# batch, restricted to the handful of parents the batch mentions.
API_SETTINGS="input_format_skip_unknown_fields = 1, input_format_allow_errors_ratio = 1, input_format_allow_errors_num = 1000000, http_skip_not_found_url_for_globs = 1, http_make_head_request = 0, engine_url_skip_empty_files = 1, http_max_tries = 10, optimize_trivial_insert_select = 0"
last=""
cd "$WORK_DIR"
while :; do
    if ! curl -fsS --max-time 20 "$API/updates.json" -o updates.json; then sleep 5; continue; fi
    cur="$(sha256sum updates.json | cut -c1-64)"
    if [ "$cur" != "$last" ]; then
        ts="$(date -u +'%Y-%m-%d %H:%M:%S')"
        items="$(jq -r '.items | join(",")' updates.json)"
        profiles="$(jq -r '.profiles | join(",")' updates.json)"
        if [ -n "$items" ]; then
            ch_query "INSERT INTO \`$DB\`.hackernews_changes
                SELECT toDateTime('$ts') AS update_time, id, deleted, CAST(if(type = '', 'story', type), 'Enum8(''story'' = 1, ''comment'' = 2, ''poll'' = 3, ''pollopt'' = 4, ''job'' = 5)'), by, time, text, dead, parent, poll, kids, url, score, title, parts, descendants
                FROM url('$API/item/{$items}.json', JSONEachRow, '$ITEM_STRUCT') WHERE id > 0 SETTINGS $API_SETTINGS" \
            && ch_query "INSERT INTO \`$DB\`.hackernews_parent_links (update_time, id, parent) SELECT update_time, id, parent FROM \`$DB\`.hackernews_changes WHERE update_time = toDateTime('$ts')" \
            && ch_query "INSERT INTO \`$DB\`.hackernews (update_time, id, deleted, type, by, time, text, dead, parent, poll, kids, url, score, title, parts, descendants, root_id)
                SELECT c.update_time, c.id, c.deleted, c.type, c.by, c.time, c.text, c.dead, c.parent, c.poll,
                       c.kids, c.url, c.score, c.title, c.parts, c.descendants,
                       multiIf(c.parent = 0, c.id,
                               p.root_id != 0, p.root_id,
                               g.root_id != 0, g.root_id,
                               c.parent) AS root_id
                FROM \`$DB\`.hackernews_changes AS c
                LEFT JOIN (
                    SELECT id, argMax(root_id, update_time) AS root_id, argMax(parent, update_time) AS parent
                    FROM \`$DB\`.hackernews
                    WHERE id IN (SELECT parent FROM \`$DB\`.hackernews_changes
                                 WHERE update_time = toDateTime('$ts') AND parent != 0)
                    GROUP BY id) AS p ON p.id = c.parent
                LEFT JOIN (
                    SELECT id, argMax(root_id, update_time) AS root_id FROM \`$DB\`.hackernews
                    WHERE id IN (SELECT parent FROM \`$DB\`.hackernews
                                 WHERE id IN (SELECT parent FROM \`$DB\`.hackernews_changes
                                              WHERE update_time = toDateTime('$ts') AND parent != 0))
                    GROUP BY id) AS g ON g.id = p.parent
                WHERE c.update_time = toDateTime('$ts')" \
            || warn "item batch failed"
        fi
        if [ -n "$profiles" ]; then
            ch_query "INSERT INTO \`$DB\`.hackernews_user_changes (update_time, id, created, karma, about, submitted)
                SELECT toDateTime('$ts'), id, created, karma, about, submitted
                FROM url('$API/user/{$profiles}.json', JSONEachRow, 'id String, created DateTime, karma Int32, about String, submitted Array(UInt32)') WHERE id != '' SETTINGS $API_SETTINGS" \
            && ch_query "INSERT INTO \`$DB\`.hackernews_users (update_time, id, created, karma, about, submitted)
                SELECT update_time, id, created, karma, about, submitted
                FROM \`$DB\`.hackernews_user_changes
                WHERE id IN ('${profiles//,/\',\'}') AND update_time = toDateTime('$ts')" \
            || warn "profile batch failed"
        fi
        for type in top new best ask show job; do
            ch_query "INSERT INTO \`$DB\`.hackernews_top (update_time, type, ids) SELECT toDateTime('$ts'), '$type', line::Array(UInt32) FROM url('$API/${type}stories.json', LineAsString)" || warn "$type list failed"
        done
        last="$cur"
    fi
    sleep 1
done
