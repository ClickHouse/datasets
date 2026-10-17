#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 30 5 * * 2
# timeout: 120h
# Tuesdays, which is a check rather than an expectation: OpenAlex releases quarterly.
#
# A snapshot cannot be diffed. It is partitioned by updated_date, so a work edited since the last
# release moves to a new partition and its old row is simply absent from the new one - there is no
# tombstone, and the merged_ids feed that used to carry deletions is frozen in legacy-data/.
# Loading only the partitions that are new would therefore accumulate every superseded version of
# every edited work, and nothing would ever remove the old one.
#
# So a new release is a full reload, and this script empties the tables before starting it.
#
# That is a deliberate choice and it has a cost: for the day or so the reload takes, the tables are
# incomplete rather than stale. The alternative is a staging copy and an atomic swap, which is what
# full_load does elsewhere in this collection - but it needs twice the storage of a 465 million row
# table plus a 5.5 billion row one, and on object storage the swap itself is a per-file CopyObject
# that would run for hours. Once a quarter, a few hours of a visibly-growing table is the better
# trade. OPENALEX_KEEP=1 skips the truncate if you would rather append and sort it out yourself.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

rm -f "$STATE_DIR/manifest.json"
release="$(oa_release)"
loaded="$(ch_query "SELECT ifNull(toString(max(snapshot_date)), '') FROM \`$DB\`.openalex_files FINAL" 2>/dev/null || echo '')"
if [ "$release" = "$loaded" ]; then
    log "release $release is already loaded; nothing to do"
    exit 0
fi

log "new release $release (loaded: ${loaded:-none})"
if [ -n "$loaded" ] && [ "${OPENALEX_KEEP:-0}" != 1 ]; then
    for t in openalex_works openalex_references openalex_authorships openalex_abstracts \
             openalex_authors openalex_sources openalex_institutions openalex_topics \
             openalex_publishers openalex_funders openalex_files; do
        ch_query "TRUNCATE TABLE IF EXISTS \`$DB\`.\`$t\`" >/dev/null
    done
    log "emptied the tables of release $loaded"
fi
exec "$DATASET_DIR/populate/run.sh"
