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
    # A cursor is only worth resuming from if it is still near the live edge.
    #
    # Last-Event-ID pins the consumer to exactly the topics and partitions it names, and the
    # names carry a datacentre: `eqiad.mediawiki.recentchange`. Wikimedia fails over between
    # eqiad and codfw, and when it does, a cursor built from what is already in the table names
    # only the datacentre that has gone quiet. The stream then delivers almost nothing - four
    # events in forty seconds, measured on 2026-11-14, against about sixteen hundred with no
    # cursor at all - and because no event from the new datacentre ever arrives, the next
    # cursor names the dead one too. It is self-sustaining, and the only symptom is a table
    # that keeps being written to at a hundredth of the real rate. It had been in that state
    # for long enough that the monitor's "5 events per second" check was reading 0.05.
    #
    # So: resume only while the table is being filled at something like the real rate. Testing
    # freshness is not enough and was tried first - a pinned cursor still delivers the odd
    # straggler, four events in forty seconds, so max(time) stays minutes old and the check
    # passes while the feed is a hundredth of what it should be. recentchange runs at about
    # forty events a second; three hundred in ten minutes is half an event a second, which no
    # healthy connection has ever been near and a pinned or aged-out cursor never beats.
    if [ -n "$cursor" ]; then
        recent="$(ch_query "SELECT count() FROM \`$DB\`.wikipedia_edits
                            WHERE time >= now() - INTERVAL 10 MINUTE" 2>/dev/null || echo 0)"
        if [ "${recent:-0}" -lt 300 ]; then
            warn "only ${recent:-0} edit(s) in the last ten minutes; connecting without a cursor"
            cursor=""
        fi
    fi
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
