#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 12h
# The whole Form EIA-930 bulk file: 665 MB down, 78 million rows up. No API key.
#
# There is no backfill to do - the file is a complete snapshot and every series carries its whole
# history on one line - so this and the updater do the same work, and running it twice on the same
# release is a no-op.
#
#   EIA930_FORCE=1   reload a release already in the table
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl wget unzip python3
create_tables

man="$WORK_DIR/manifest.json"
FETCH_FORCE=1 fetch "$EIA930_MANIFEST" "$man"
release="$(eia930_release "$man")"
[ -n "$release" ] || die "could not read EBA's last_updated from the manifest"

loaded="$(ch_query "SELECT ifNull(toString(max(toDate(period_end))), '') FROM \`$DB\`.eia930_series" 2>/dev/null || echo '')"
log "EIA stamps this release $release; the table holds data to ${loaded:-nothing}"

zip="$WORK_DIR/EBA.zip"
eia930_fetch "$zip"
eia930_load "$zip" "$release"
rm -f "$zip"
log "done: $(table_rows eia930) rows"
