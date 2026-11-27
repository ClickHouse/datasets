#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 15 12 * * *
# timeout: 230h
# disk: 200G
# The bucket is synchronised once a month and its key index rewritten then. Asking daily costs
# one HEAD; when the index has not changed since the last finished run, there is nothing to do.
# When it has - or the last run left units failed - this is the populate again, which loads only
# what the table does not have yet.
#
# The long timeout is for the first run: until the initial backfill has finished, this is the
# backfill, picking up wherever it was stopped. The dataset lock keeps two from overlapping.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl
create_tables

lm="$(curl -fsSI --max-time 60 -A "$OFFIMG_UA" "$OFFIMG_BASE/data/data_keys.gz" \
      | tr -d '\r' | sed -n 's/^[Ll]ast-[Mm]odified: //p')"
[ -n "$lm" ] || die "could not HEAD the bucket's key index"
done_already="$(ch_query "
    SELECT count() FROM \`$DB\`.openfoodfacts_images_index FINAL
    WHERE last_modified = toDateTime($(date -u -d "$lm" +%s)) AND units_failed = 0")"
if [ "$done_already" != 0 ]; then
    log "index of $lm already loaded in full; nothing to do"
    exit 0
fi
# offimg_run, not populate/run.sh: a child script would try the dataset lock this one holds and
# exit 0 at once, reporting "another instance is running" - a no-op that looks like success.
table_exists openfoodfacts_products || die "openfoodfacts_products is not loaded; the image metadata comes from it"
offimg_run
