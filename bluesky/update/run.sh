#!/usr/bin/env bash
# runner: inline
# mode: daemon
# Streams the Jetstream websocket firehose into the table, rotating between the four public endpoints
# and resuming from one second before the connection dropped.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
ensure_prereqs clickhouse websocat
create_tables
hosts=(jetstream1.us-east.bsky.network jetstream2.us-east.bsky.network jetstream1.us-west.bsky.network jetstream2.us-west.bsky.network)
i=0
while :; do
    host="${hosts[$i]}"
    cursor="$(sql_scalar "toUnixTimestamp64Micro(now64(6) - INTERVAL 1 SECOND)")"
    log "connecting to $host (cursor $cursor)"
    websocat --exit-on-eof --max-messages-rev 100000 --ping-interval 1 --ping-timeout 5 "wss://${host}/subscribe?wantedCollections=app.*&cursor=${cursor}" \
        | ch --max_insert_block_size 100000 --min_insert_block_size_rows 100000 --query "INSERT INTO \`$DB\`.bluesky (data) FORMAT JSONAsObject" \
        || warn "stream from $host ended with an error"
    i=$(( (i + 1) % ${#hosts[@]} ))
    sleep 1
done
