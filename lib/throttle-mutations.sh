#!/usr/bin/env bash
# Keep at most <limit> mutations of one table running at a time, until it has none left to do.
#
#   throttle-mutations.sh <db.table> <limit>
#
# A plain MergeTree has no limit of its own on running mutations: the pool starts as many as it has
# slots. On 2026-12-22 that was 42 index rebuilds of minicrawl side by side. Each fits in memory and
# together they do not, so from 20:00 to 02:00 28 parts were built and 952 attempts were killed.
#
# What there is, is number_of_free_entries_in_pool_to_execute_mutation: a mutation starts only
# while the pool has that many free slots. With F slots free and R of ours running, F - (limit - R) + 1
# lets exactly limit - R more start. It is recomputed as the pool moves. Once what is left fits under
# the limit it goes to 0 (the writer-wide value) and stays there. Running mutations are never stopped.
set -uo pipefail
source "${REPO_ROOT:-/home/ubuntu/datasets}/lib/common.sh"
load_config
set +e

fq="$1"; limit="$2"; db="${fq%%.*}"; t="${fq#*.}"; prev=""
set_free() {
    [ "$1" = "$prev" ] && return 0
    ch_query "ALTER TABLE \`$db\`.\`$t\` MODIFY SETTING number_of_free_entries_in_pool_to_execute_mutation = $1" && prev="$1"
}
trap 'set_free 0' EXIT
trap 'exit 1' INT TERM
while :; do
    row="$(ch_query "SELECT
        (SELECT count() FROM system.mutations WHERE database = '$db' AND table = '$t' AND NOT is_done),
        (SELECT max(parts_to_do) FROM system.mutations WHERE database = '$db' AND table = '$t' AND NOT is_done),
        (SELECT count() FROM system.merges WHERE database = '$db' AND table = '$t' AND is_mutation),
        (SELECT value FROM system.metrics WHERE metric = 'BackgroundMergesAndMutationsPoolSize'),
        (SELECT value FROM system.metrics WHERE metric = 'BackgroundMergesAndMutationsPoolTask') FORMAT TSV")"
    # No answer is not "nothing left": ask again.
    [ -n "$row" ] || { sleep 20; continue; }
    IFS=$'\t' read -r pending parts running size busy <<<"$row"
    [ "$pending" = 0 ] && break
    if [ "$parts" -le "$limit" ]; then n=0
    elif [ "$running" -ge "$limit" ]; then n="$size"
    else n=$(( size - busy - (limit - running) + 1 )); [ "$n" -ge 0 ] || n=0
    fi
    set_free "$n"
    # A table that could not start a mutation tries again later and later, up to ten minutes apart, and
    # a changed setting does not wake it. This does; merges are not stopped, so it changes nothing else.
    [ "$running" -ge "$limit" ] || ch_query "SYSTEM START MERGES \`$db\`.\`$t\`"
    [ $(( SECONDS / 600 )) = "${tick:-}" ] || { tick=$(( SECONDS / 600 ))
        log "$fq: $parts part(s) to do, $running running (limit $limit), pool $busy/$size, free slots required $n"; }
    sleep 20
done
log "$fq: no mutations left"
