#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 40 5 * * 1
# timeout: 2h
# Weekly, and usually a no-op.
#
# The World Bank publishes WDI on a quarterly cycle - April, July, September and December - with
# corrections in between, and a release RESTATES HISTORY rather than appending to it: a country's
# 1994 GDP changes when its statistical office rebases, and a new indicator arrives with sixty
# years of back data. There is nothing incremental to fetch, so the only question each week is
# whether the zip has changed, and the cheap way to ask is a conditional GET.
#
# If it has, this is the populate script: download, unpack, replace all four tables. Three minutes
# of work once a quarter is not worth a more careful answer than that.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl unzip python3
create_tables

stamp="$STATE_DIR/last-modified"
zip="$WORK_DIR/WDI_CSV.zip"
dir="$WORK_DIR/wdi"

# Last-Modified is what the Bank's CDN serves; ETag is absent on this object. If the header is
# missing entirely the comparison fails open and we reload, which is the safe direction.
now="$(curl -sSI --fail --max-time 120 -L "$WDI_URL" 2>/dev/null \
       | awk 'BEGIN{IGNORECASE=1} /^last-modified:/{sub(/^[^:]*: */, ""); print; exit}' | tr -d '\r')"
if [ -n "$now" ] && [ -f "$stamp" ] && [ "$now" = "$(cat "$stamp")" ]; then
    log "no new release (Last-Modified: $now)"
    exit 0
fi
log "new release${now:+ (Last-Modified: $now)}; reloading"

fetch "$WDI_URL" "$zip"
wdi_unpack "$zip" "$dir"
wdi_load "$dir"
rm -rf "$dir" "$zip"
[ -n "$now" ] && printf '%s\n' "$now" > "$stamp"
log "done: $(table_rows world_bank_wdi) observations"
