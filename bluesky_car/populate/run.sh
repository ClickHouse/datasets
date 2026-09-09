#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 240h
# Mirrors the whole network, one chunk at a time, until every host is exhausted. This is a job of days:
# ~21 M repositories, ~0.7 TB to download and ~1.6 B records. It is safe to interrupt and rerun - the
# enumeration keeps its place and the records table is a ReplacingMergeTree - and BLUESKY_CAR_REPOS
# stops it early at a given number of repositories if a sample is all you want.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse python3
python3 -c 'import libipld' 2>/dev/null || python3 -m pip install --quiet --break-system-packages libipld
create_tables

chunk="${BLUESKY_CAR_CHUNK:-10000}"   # smaller chunks: a stall or an interruption costs less
limit="${BLUESKY_CAR_REPOS:-0}"          # 0 means the whole network
done_before="$(table_rows bluesky_car_repos)"
log "starting from $done_before repositories already mirrored (chunks of $chunk)"

# A chunk that fails is retried rather than ending the run. Over weeks the network will drop
# connections, a PDS will misbehave and the writer will occasionally refuse one - none of which should
# cost the whole job. The chunk's repositories are still on the queue (see inflight.jsonl), so a retry
# refetches them and the ReplacingMergeTree absorbs anything that arrived twice.
fails=0
while :; do
    rc=0
    bluesky_car_chunk bluesky_car_records bluesky_car_repos "$chunk" || rc=$?
    if [ "$rc" != 0 ] && [ "$rc" != 3 ]; then
        fails=$((fails + 1))
        [ "$fails" -lt 20 ] || die "$fails consecutive chunk failures; stopping"
        log "chunk failed (attempt $fails), retrying in $((fails * 60))s"
        sleep $((fails * 60))
        continue
    fi
    fails=0
    repos="$(table_rows bluesky_car_repos)"
    log "$repos repositories, $(table_rows bluesky_car_records) records"
    if [ "$rc" = 3 ]; then log "every host is exhausted"; break; fi
    if [ "$limit" != 0 ] && [ "$((repos - done_before))" -ge "$limit" ]; then
        log "reached the BLUESKY_CAR_REPOS limit of $limit"; break
    fi
done
log "done: $(table_rows bluesky_car_records) records from $(table_rows bluesky_car_repos) repositories"
