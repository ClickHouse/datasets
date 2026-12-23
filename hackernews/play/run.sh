#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 24h
# Imports what the older Hacker News tables of play.clickhouse.com (database `default`) saw and this dataset did not:
#   hackernews_changes_items    -> hackernews_changes        item versions since 2024-04-06
#   hackernews_changes_profiles -> hackernews_user_changes   profile versions, and the latest ones to hackernews_users
#   hackernews_top              -> hackernews_top            the ranked lists since 2024-04-06
#   hackernews_history          -> hackernews                four million items the published history never had
# then asks the API for the ids nobody has, and recomputes root_id where a missing ancestor had made it wrong.
#
# Not imported: `default.hackernews`, a copy of 2023-08. Of its 111,059 rows that differ from anything here, 91,899 differ
# only by a newline inserted before every `{`, it has no observation time, and most of the rest would undo what the site
# did on request since: names replaced with `_0w8t`, texts replaced with [url-redacted].
#
# Runs beside the update daemon, which holds the `write` lock for ever; it only adds rows. Every step can be repeated.
# The body is a function so that editing this file cannot reach a running copy.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

SCRATCH="${HACKERNEWS_PLAY_SCRATCH:-hn_play_scratch}"     # on the writer's local disk; dropped by hand when all is verified
UNTIL="2026-12-22 17:00:00"                               # a fixed end, so that a repeated run copies the same rows
OURS_FROM="2026-11-15 18:03:48"                           # the first observation of our own daemon
API="https://hacker-news.firebaseio.com/v0"
JOBS="${HACKERNEWS_PLAY_JOBS:-6}"

ENUM="Enum8('story' = 1, 'comment' = 2, 'poll' = 3, 'pollopt' = 4, 'job' = 5)"
CONTENT="deleted, type, by, time, text, dead, parent, poll, kids, url, score, title, parts, descendants"
ITEM="update_time, id, $CONTENT"
HASH="sipHash64(id, $CONTENT)"
PROFILE="update_time, id, created, karma, about, submitted, submitted_count"
ITEM_STRUCT="id UInt32, deleted UInt8, type String, by String, time DateTime, text String, dead UInt8, parent UInt32, poll UInt32, kids Array(UInt32), url String, score Int32, title String, parts Array(UInt32), descendants Int32"

play() { curl -fsS --max-time 600 "https://play.clickhouse.com/?user=play" --data-binary "$1"; }

create_scratch() {
    ch_query "CREATE DATABASE IF NOT EXISTS $SCRATCH"
    local t
    for t in items history api new; do
        ch_query "CREATE TABLE IF NOT EXISTS $SCRATCH.$t (update_time DateTime, id UInt32, deleted UInt8, type $ENUM,
            by LowCardinality(String), time DateTime, text String, dead UInt8, parent UInt32, poll UInt32, kids Array(UInt32),
            url String, score Int32, title String, parts Array(UInt32), descendants Int32)
            ENGINE = MergeTree ORDER BY (id, update_time) SETTINGS number_of_free_entries_in_pool_to_execute_mutation = 0"
    done
    ch_query "CREATE TABLE IF NOT EXISTS $SCRATCH.top (update_time DateTime,
        type Enum8('top' = 1, 'new' = 2, 'best' = 3, 'ask' = 4, 'show' = 5, 'job' = 6), ids Array(UInt32))
        ENGINE = MergeTree ORDER BY (type, update_time) SETTINGS number_of_free_entries_in_pool_to_execute_mutation = 0"
    ch_query "CREATE TABLE IF NOT EXISTS $SCRATCH.profiles (update_time DateTime, about String, created DateTime, id String,
        karma Int32, submitted Array(UInt32), submitted_count UInt32)
        ENGINE = MergeTree ORDER BY (id, update_time)
        SETTINGS max_compress_block_size = 16777216, number_of_free_entries_in_pool_to_execute_mutation = 0"
}

# Play gives the anonymous user 1 GB of result per query and 600 seconds of execution per hour, so a table is copied in key
# ranges of a few hundred megabytes, and a quota that has run out is waited for rather than counted as a failure.
#   ranges <key> <file of boundaries>  ->  one predicate per line
ranges() {
    awk -v k="$1" 'NR == 1 { print k " < " $0 } NR > 1 { print k " >= " p " AND " k " < " $0 } { p = $0 }
                   END { print k " >= " p }' "$2"
}

plan() {
    local n; n() { seq -s, 1 $(($1 - 1)) | sed -E "s|([0-9]+)|\1/$1|g"; }
    mkdir -p "$WORK_DIR/done"
    [ ! -s "$WORK_DIR/plan.tsv" ] || return 0
    play "SELECT DISTINCT arrayJoin(quantilesExact($(n 160))(id)) AS b FROM default.hackernews_changes_items ORDER BY b" > "$WORK_DIR/items.b"
    play "SELECT DISTINCT arrayJoin(quantilesExact($(n 80))(id)) AS b FROM default.hackernews_history ORDER BY b" > "$WORK_DIR/history.b"
    play "SELECT DISTINCT toUInt32(arrayJoin(quantilesExact($(n 50))(update_time))) AS b FROM default.hackernews_top ORDER BY b" > "$WORK_DIR/top.b"
    # A profile row is anything between 50 bytes and 130 KB, so its ranges are cut by size and may end inside one user.
    play "SELECT '(''' || id || ''', ' || toUInt32(update_time) || ')' FROM (
              SELECT id, update_time, intDiv(sum(60 + length(about) + 4 * submitted_count)
                         OVER (ORDER BY id, update_time ROWS UNBOUNDED PRECEDING), 350000000) AS g
              FROM default.hackernews_changes_profiles)
          WHERE g > 0 ORDER BY g, id, update_time LIMIT 1 BY g" > "$WORK_DIR/profiles.b"
    {
        ranges id "$WORK_DIR/items.b"                 | awk '{ print "items\t" NR "\thackernews_changes_items\t" $0 }'
        ranges id "$WORK_DIR/history.b"               | awk '{ print "history\t" NR "\thackernews_history\t" $0 }'
        ranges update_time "$WORK_DIR/top.b"          | awk '{ print "top\t" NR "\thackernews_top\t" $0 }'
        ranges "(id, update_time)" "$WORK_DIR/profiles.b" | awk '{ print "profiles\t" NR "\thackernews_changes_profiles\t" $0 }'
    } > "$WORK_DIR/plan.tmp"
    mv "$WORK_DIR/plan.tmp" "$WORK_DIR/plan.tsv"
}

copy_slice() {
    local t i src where cols err try=0
    IFS=$'\t' read -r t i src where <<<"$1"
    [ ! -e "$WORK_DIR/done/$t.$i" ] || return 0
    where="$where AND update_time < '$UNTIL'"
    cols="$(ch_query "SELECT arrayStringConcat(groupArray(name), ', ') FROM system.columns WHERE database = '$SCRATCH' AND table = '$t'")"
    while :; do
        # A failed insert may have committed some of its blocks.
        [ "$(ch_query "SELECT count() FROM $SCRATCH.$t WHERE $where")" = 0 ] || ch_query "DELETE FROM $SCRATCH.$t WHERE $where"
        if err="$(ch_query "INSERT INTO $SCRATCH.$t ($cols) SELECT $cols
                FROM remoteSecure('play.clickhouse.com:9440', 'default', '$src', 'play', '') WHERE $where
                SETTINGS max_threads = 4, max_insert_threads = 2" 2>&1)"; then
            touch "$WORK_DIR/done/$t.$i"
            return 0
        fi
        case "$err" in
            *QUOTA_EXCEEDED*) sleep 300 ;;
            *) try=$((try + 1)); warn "$t slice $i: $(head -c 400 <<<"$err")"; [ "$try" -lt 5 ] || return 1; sleep $((try * 10)) ;;
        esac
    done
}

copy_all() {
    export -f copy_slice; export SCRATCH UNTIL LIB_DIR
    log "copying $(wc -l < "$WORK_DIR/plan.tsv") slices from Play"
    xargs -d '\n' -P "$JOBS" -I{} bash -c 'source "$LIB_DIR/common.sh"; load_config; copy_slice "$1"' _ {} < "$WORK_DIR/plan.tsv" \
        || die "some slices could not be copied"
    # history is a ReplacingMergeTree, which merges between the copy and the count: distinct ids there, rows elsewhere.
    local t src what here there
    for t in items history top profiles; do
        case "$t" in
            items) src=hackernews_changes_items; what="count()" ;;
            history) src=hackernews_history; what="uniqExact(id)" ;;
            top) src=hackernews_top; what="count()" ;;
            profiles) src=hackernews_changes_profiles; what="count()" ;;
        esac
        here="$(ch_query "SELECT $what FROM $SCRATCH.$t WHERE update_time < '$UNTIL'")"
        there="$(play "SELECT $what FROM default.$src WHERE update_time < '$UNTIL'")"
        [ "$here" -ge "$there" ] || die "$t: copied $here of $there"
        log "$t: $here copied, $there on Play"
    done
}

# Every step below checks whether it has been done by a marker written after the atomic move.
once() { [ -e "$WORK_DIR/done/$1" ] || { "$1" || die "$1 failed"; touch "$WORK_DIR/done/$1"; log "$1: done"; }; }

# Two daemons polling the same feed see the same version at different seconds. From the day ours started, only versions whose
# content it did not record are taken - it missed about 350,000 while it was down.
import_item_changes() {
    local s; s="$(create_staging hackernews_changes hackernews_changes_play)"
    ch_query "INSERT INTO \`$DB\`.$s ($ITEM)
        SELECT DISTINCT $ITEM FROM $SCRATCH.items
        WHERE update_time < '$OURS_FROM' OR $HASH NOT IN (SELECT $HASH FROM \`$DB\`.hackernews_changes)
        SETTINGS max_threads = 16, max_insert_threads = 4" || return 1
    # And the versions only the history table kept, of the items we have in another version.
    ch_query "INSERT INTO \`$DB\`.$s ($ITEM)
        SELECT DISTINCT $ITEM FROM $SCRATCH.history
        WHERE id IN (SELECT id FROM \`$DB\`.hackernews)
          AND $HASH NOT IN (SELECT $HASH FROM $SCRATCH.items)
          AND $HASH NOT IN (SELECT $HASH FROM \`$DB\`.hackernews_changes)
          AND $HASH NOT IN (SELECT $HASH FROM \`$DB\`.hackernews)
        SETTINGS max_threads = 16, max_insert_threads = 2" && append_from_staging hackernews_changes "$s"
}

# One INSERT per 1 GB of profiles, which is one part, so that a failed one can be repeated and none needs much memory. A single
# INSERT made 1,397 parts, and merging them all at once took the server to its memory limit. `ranges` cut every 350 MB.
profile_chunk() {
    local try
    for try in $(seq 30); do
        ch_query "INSERT INTO \`$DB\`.hackernews_user_changes_play ($PROFILE) SELECT $PROFILE FROM $SCRATCH.profiles WHERE $1
            SETTINGS max_threads = 2, max_insert_threads = 1, min_insert_block_size_rows = 0,
                min_insert_block_size_bytes = 3000000000, max_memory_usage = 10000000000" && return 0
        sleep 20
    done
    return 1
}

import_user_changes() {
    local s i; s="$(create_staging hackernews_user_changes hackernews_user_changes_play)"
    ch_query "ALTER TABLE \`$DB\`.$s MODIFY SETTING max_parts_to_merge_at_once = 12" || return 1
    awk 'NR % 3 == 0' "$WORK_DIR/profiles.b" > "$WORK_DIR/chunks.b"
    export -f profile_chunk; export SCRATCH PROFILE LIB_DIR
    ranges "(id, update_time)" "$WORK_DIR/chunks.b" \
        | xargs -d '\n' -P 3 -I{} bash -c 'source "$LIB_DIR/common.sh"; load_config; profile_chunk "$1"' _ {} || return 1
    # What our own daemon saw before it began to write this table is whatever hackernews_users has not merged away.
    ch_query "INSERT INTO \`$DB\`.$s ($PROFILE) SELECT $PROFILE FROM \`$DB\`.hackernews_users
        WHERE (id, update_time) NOT IN (SELECT id, update_time FROM $SCRATCH.profiles)
          AND (id, update_time) NOT IN (SELECT id, update_time FROM \`$DB\`.hackernews_user_changes)" || return 1
    # Give the tiered merges half an hour before compact_staging merges whatever is left in one go.
    for i in $(seq 90); do
        [ "$(ch_query "SELECT count() FROM system.parts WHERE active AND database = '$DB' AND table = '$s'")" -gt 24 ] || break
        sleep 20
    done
    append_from_staging hackernews_user_changes "$s"
}

import_users() {
    ch_query "INSERT INTO \`$DB\`.hackernews_users ($PROFILE)
        SELECT p.update_time, p.id, p.created, p.karma, p.about, p.submitted, p.submitted_count
        FROM $SCRATCH.profiles AS p
        INNER JOIN (
            SELECT id, max(update_time) AS t FROM $SCRATCH.profiles GROUP BY id
            HAVING (id, t) NOT IN (SELECT n.id, n.t FROM (SELECT id, max(update_time) AS t FROM $SCRATCH.profiles GROUP BY id) AS n
                                   INNER JOIN (SELECT id, max(update_time) AS t FROM \`$DB\`.hackernews_users GROUP BY id) AS o
                                   ON o.id = n.id WHERE o.t >= n.t)
        ) AS l ON l.id = p.id AND l.t = p.update_time
        SETTINGS max_threads = 8, max_insert_threads = 2"
}

import_top() {
    local s; s="$(create_staging hackernews_top hackernews_top_play)"
    ch_query "INSERT INTO \`$DB\`.$s (update_time, type, ids) SELECT update_time, type, ids FROM $SCRATCH.top
        WHERE update_time < '$OURS_FROM'
           OR toStartOfMinute(update_time) NOT IN (SELECT toStartOfMinute(update_time) FROM \`$DB\`.hackernews_top)
        SETTINGS max_threads = 8, max_insert_threads = 2" && append_from_staging hackernews_top "$s"
}

# The ids neither side has, from the API. It answers null for the few that do not exist.
fetch_batch() {
    ch_query "INSERT INTO $SCRATCH.api ($ITEM) SELECT now(), id, deleted, if(type = '', 'story', type), by, time, text, dead,
            parent, poll, kids, url, score, title, parts, descendants
        FROM url('$API/item/{$1}.json', JSONEachRow, '$ITEM_STRUCT') WHERE id > 0
        SETTINGS input_format_skip_unknown_fields = 1, input_format_allow_errors_ratio = 1, input_format_allow_errors_num = 1000000,
            http_skip_not_found_url_for_globs = 1, http_make_head_request = 0, engine_url_skip_empty_files = 1, http_max_tries = 10,
            max_download_threads = 1, max_threads = 64, optimize_trivial_insert_select = 0"
}
fetch_holes() {
    local last; last="$(ch_query "SELECT max(id) FROM \`$DB\`.hackernews")" || return 1
    ch_query "SELECT arrayJoin(arrayMap(a -> arrayStringConcat(a, ','), arraySplit((x, i) -> i % 500 = 1, a, arrayEnumerate(a)))) FROM (
        SELECT groupArray(number) AS a FROM (
            SELECT number FROM numbers(1, $last)
            WHERE number NOT IN (SELECT id FROM \`$DB\`.hackernews) AND number NOT IN (SELECT id FROM $SCRATCH.api)
              AND number NOT IN (SELECT id FROM $SCRATCH.history) AND number NOT IN (SELECT id FROM $SCRATCH.items)
            ORDER BY number))" > "$WORK_DIR/holes" || return 1
    log "asking the API for $(tr ',' '\n' < "$WORK_DIR/holes" | grep -c .) ids"
    export -f fetch_batch; export SCRATCH API ITEM ITEM_STRUCT LIB_DIR
    xargs -d '\n' -P 4 -I{} bash -c 'source "$LIB_DIR/common.sh"; load_config; fetch_batch "$1"' _ {} < "$WORK_DIR/holes"
}

# The newest version of every item we lack or have an older version of.
import_items() {
    ch_query "TRUNCATE TABLE $SCRATCH.new"
    ch_query "INSERT INTO $SCRATCH.new ($ITEM)
        WITH seen AS (SELECT id, max(update_time) AS t FROM (
                SELECT id, update_time FROM $SCRATCH.history UNION ALL
                SELECT id, update_time FROM $SCRATCH.items UNION ALL
                SELECT id, update_time FROM $SCRATCH.api) GROUP BY id),
             wanted AS (SELECT s.id AS id, s.t AS t FROM seen AS s
                LEFT JOIN (SELECT id, max(update_time) AS t FROM \`$DB\`.hackernews GROUP BY id) AS o ON o.id = s.id WHERE s.t > o.t)
        SELECT $ITEM FROM (
            SELECT $ITEM FROM $SCRATCH.history WHERE (id, update_time) IN (SELECT id, t FROM wanted) UNION ALL
            SELECT $ITEM FROM $SCRATCH.items WHERE (id, update_time) IN (SELECT id, t FROM wanted) UNION ALL
            SELECT $ITEM FROM $SCRATCH.api WHERE (id, update_time) IN (SELECT id, t FROM wanted))
        LIMIT 1 BY id
        SETTINGS max_threads = 16, max_bytes_before_external_group_by = 8000000000" || return 1
    # The version of an item we had becomes history when a newer one replaces it.
    ch_query "INSERT INTO \`$DB\`.hackernews_changes ($ITEM)
        SELECT $ITEM FROM \`$DB\`.hackernews FINAL
        WHERE id IN (SELECT id FROM $SCRATCH.new) AND $HASH NOT IN (SELECT $HASH FROM $SCRATCH.new)
          AND $HASH NOT IN (SELECT $HASH FROM \`$DB\`.hackernews_changes)
        SETTINGS max_threads = 16, max_insert_threads = 2" || return 1
    ch_query "INSERT INTO \`$DB\`.hackernews_parent_links (update_time, id, parent) SELECT update_time, id, parent FROM $SCRATCH.new" || return 1
    # root_id is a placeholder here; fix_roots, next, resolves it with every ancestor in place.
    ch_query "INSERT INTO \`$DB\`.hackernews ($ITEM, root_id) SELECT $ITEM, if(parent = 0, id, parent) FROM $SCRATCH.new
        SETTINGS max_threads = 8, max_insert_threads = 2"
}

# Resolved in clickhouse-local, like populate does, and written back as a row of the same version: of two rows with equal
# update_time a ReplacingMergeTree keeps the one inserted last. Safe to repeat, and to run beside the daemon.
fix_roots() {
    rm -rf "$WORK_DIR/roots-db"
    ch_query "SELECT id, argMax(parent, update_time), argMax(root_id, update_time) FROM \`$DB\`.hackernews FINAL GROUP BY id FORMAT TSV" > "$WORK_DIR/parents.tsv" || return 1
    ch_query "DROP TABLE IF EXISTS $SCRATCH.roots"
    ch_query "CREATE TABLE $SCRATCH.roots (id UInt32, root_id UInt32) ENGINE = MergeTree ORDER BY id"
    clickhouse local --path "$WORK_DIR/roots-db" --multiquery "
        CREATE DICTIONARY parents (id UInt64, parent UInt64 HIERARCHICAL) PRIMARY KEY id
            SOURCE(FILE(path '$WORK_DIR/parents.tsv' format 'TSV')) LAYOUT(HASHED()) LIFETIME(0)
            SETTINGS(input_format_tsv_allow_variable_number_of_columns = 1);
        SELECT id, r AS root_id FROM (
            SELECT c1 AS id, c3, if(c2 = 0, c1, arrayConcat([c2], dictGetHierarchy('parents', c2))[-1]) AS r
            FROM file('$WORK_DIR/parents.tsv', TSV, 'c1 UInt64, c2 UInt64, c3 UInt64')) WHERE r != c3 FORMAT Native" \
      | ch --query "INSERT INTO $SCRATCH.roots FORMAT Native" || return 1
    rm -rf "$WORK_DIR/roots-db" "$WORK_DIR/parents.tsv"
    log "root_id to correct: $(ch_query "SELECT count() FROM $SCRATCH.roots")"
    ch_query "INSERT INTO \`$DB\`.hackernews ($ITEM, root_id)
        SELECT h.* EXCEPT (root_id), r.root_id
        FROM (SELECT $ITEM, root_id FROM \`$DB\`.hackernews FINAL WHERE id IN (SELECT id FROM $SCRATCH.roots)) AS h
        INNER JOIN $SCRATCH.roots AS r ON r.id = h.id
        SETTINGS max_threads = 8, max_insert_threads = 2"
}

main() {
    ensure_prereqs clickhouse curl
    create_tables
    create_scratch
    # Named steps run alone: lib/run.sh hackernews play --local -- fix_roots
    if [ $# -gt 0 ]; then local step; for step in "$@"; do [ "$step" = fix_roots ] || { once "$step"; continue; }; "$step" || die "$step failed"; log "$step: done"; done; return; fi
    plan
    copy_all
    once import_item_changes
    once import_top
    once import_user_changes
    once import_users
    once fetch_holes
    once import_items
    fix_roots || die "fix_roots failed"
    log "done: $(table_rows hackernews) items, $(table_rows hackernews_changes) item versions, $(table_rows hackernews_user_changes) profile versions, $(table_rows hackernews_top) ranked lists"
}
main "$@"
exit
