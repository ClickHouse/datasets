#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 30 4 * * *
# timeout: 24h
# Pulls what the upstream service has added since the last run.
#
# Follows a timestamp watermark rather than re-examining the slices the initial import used. The
# table is sorted by the Morton curve, not by time, so new rows land scattered across every slice
# and a slice-by-slice comparison would re-copy the whole table for a day's worth of additions.
# `timestamp > max(timestamp)` costs one scan of a DateTime column at the source and transfers
# only what is new.
#
# Two things it will miss, both deliberate: rows sharing the exact second of the previous high
# water mark, and rows the feed delivers late with an older timestamp. Neither matters for a map
# of where ships are; a periodic re-run of populate/run.sh with the markers cleared is the
# backstop if the copy ever needs to be exact again.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$REPO_ROOT/lib/cloud-import.sh"
ensure_prereqs clickhouse
export CLOUD_PREFIX=ADSB
cloud_require
create_tables

ais_update_table() { # <source> <dest>
    local src="$1" dst="$2" w before after
    before="$(table_rows "$dst")"
    if [ "$before" = 0 ]; then warn "$dst is empty; run populate first"; return 0; fi
    w="$(ch_query "SELECT max(timestamp) FROM \`$DB\`.\`$dst\`")"
    log "$dst: fetching rows after $w"
    cloud_client --query "SELECT * FROM \`$CLOUD_DB\`.\`$src\` WHERE timestamp > '$w' FORMAT Native" \
        | ch --query "INSERT INTO \`$DB\`.\`$dst\` FORMAT Native" || die "$dst: update failed"
    after="$(table_rows "$dst")"
    log "$dst: $(printf "%'d" "$((after - before))") new rows, $(printf "%'d" "$after") total"
}

ais_update_table ais_vessel_names ais_vessel_names
ais_update_table ais_mercator ais_positions
