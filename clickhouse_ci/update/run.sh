#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 22 * * * *
# timeout: 6h
# Hourly: the jobs of the last three days that have new rows at the source. Once a day, also the older days that have grown.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse
cloud_require
[ -n "$(state_get populated)" ] || { log "not populated yet"; exit 0; }
ci_prepare || die "could not prepare"

today="$(date -u -d 00:00 +%s)"; recent=$(( today - 2 * 86400 ))
for (( d = recent; d <= today; d += 86400 )); do
    ci_sync_retrying "$d" $(( d + 86400 )) || die "$(date -u -d "@$d" +%F) did not load; the next run starts from what is there"
done

if [ $(( $(date +%s) - $(state_get days_checked 0) )) -gt 80000 ]; then
    ci_short_days > "$WORK_DIR/short" || die "could not compare the days"
    while IFS=$'\t' read -r d _ <&3; do
        [ "$d" -lt "$recent" ] || continue
        ci_sync_retrying "$d" $(( d + 86400 )) || die "$(date -u -d "@$d" +%F) did not load"
    done 3< "$WORK_DIR/short"
    state_set days_checked "$(date +%s)"
fi
