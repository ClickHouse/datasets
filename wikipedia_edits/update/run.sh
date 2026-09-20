#!/usr/bin/env bash
# runner: inline
# mode: daemon
# Consumes the Server-Sent Events stream of recent changes. On reconnect, resumes from the last Kafka
# offsets stored in the table itself (data.meta.topic / partition / offset), so no events are lost.
# One part per 5000 events, about two minutes at the usual ~40 events/s: every part is a directory of
# objects on R2, so smaller blocks multiply the write operations.
#
# The connection is recycled every 5 minutes on purpose. A streaming INSERT does not publish its parts
# as it goes - measured on both an R2 and a local disk, nothing is visible to a SELECT until the query
# ends - so the freshness of the table is exactly the lifetime of one curl. Left to itself the stream
# runs for about 15 minutes before the server drops it, which put the table 15 minutes behind and made
# the monitor's 10-minute freshness check fail roughly a third of the time. Resuming is lossless (the
# cursor below comes from the table), so the only cost is a reconnect.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
ensure_prereqs clickhouse curl
create_tables
while :; do
    cursor="$(ch_query "
        SELECT toJSONString(groupArray(tuple(topic, partition, offset)))
        FROM (SELECT data.meta.topic.:String AS topic, data.meta.partition.:Int64 AS partition, max(data.meta.offset.:Int64) AS offset
              FROM \`$DB\`.wikipedia_edits WHERE time >= now() - INTERVAL 1 DAY AND topic != '' GROUP BY topic, partition ORDER BY topic, partition)
        FORMAT TSVRaw SETTINGS output_format_json_quote_64bit_integers = 0, output_format_json_named_tuples_as_objects = 1, enable_named_columns_in_function_tuple = 1")"
    [ "$cursor" != "[]" ] || cursor=""
    log "connecting (cursor: ${cursor:0:120})"
    # No `Accept: application/json`: with it the endpoint drops the SSE framing (and the `id:` lines
    # that Last-Event-ID resumes from) and streams bare JSON objects, so nothing matched `^data: `.
    if curl -sS --no-buffer --globoff --max-time 300 ${cursor:+-H "Last-Event-ID: $cursor"} "https://stream.wikimedia.org/v2/stream/recentchange" \
        | grep --line-buffered '^data: ' | sed -u 's/^data: //' \
        | ch --max_insert_block_size 5000 --min_insert_block_size_rows 5000 --query "INSERT INTO \`$DB\`.wikipedia_edits (data) FORMAT JSONAsObject"
    then status=(0 0 0 0); else status=("${PIPESTATUS[@]}"); fi
    # 28 is our own --max-time expiring, which is how a cycle is supposed to end: curl closes the pipe,
    # the client finishes the INSERT and the events of the last five minutes become visible.
    case "${status[0]}:${status[3]}" in 0:0|28:0) ;; *) warn "stream ended with an error (curl ${status[0]}, insert ${status[3]})" ;; esac
    sleep 2
done
