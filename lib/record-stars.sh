#!/usr/bin/env bash
# Appends a snapshot of every dataset's star count to datasets.dataset_stars.
#
#   lib/record-stars.sh
#
# Scheduled daily by lib/cron.sh. The stars are collected on the ClickHouse Cloud service in
# LOGS_CH_* (config.env), table default.stars, which nobody outside can read; the copy here is
# published with the collection (see infra/writer/dataset_stars.sql), and it is what the website
# shows and sorts by.
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
load_config
source "$REPO_ROOT/lib/cloud-import.sh"
DATASET=dataset_stars
CLOUD_PREFIX=LOGS
CLOUD_DB=default
cloud_require

# On the monitoring disk, beside datasets.table_stats: it belongs to no dataset.
DATASET=monitoring create_table "$REPO_ROOT/infra/writer/dataset_stars.sql"

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

# A dataset is a directory of the repository that defines a table - the rule lib/record-stats.sh
# uses. The source takes any name it is sent, and scanners probing the site have starred
# `swagger-ui`, `v1` and `api-docs`; those are not ours to publish.
for f in "$REPO_ROOT"/*/*.sql; do
    if grep -q '^ATTACH TABLE ' "$f"; then basename "$(dirname "$f")"; fi
done | sort -u > "$tmp/datasets"

# The states merged on the service, so only the counts ever leave it - see the table's comment.
cloud_client --query "
    SELECT dataset, uniqCombinedMerge(stars)
    FROM $CLOUD_DB.stars
    GROUP BY dataset
    FORMAT TSV" > "$tmp/stars" || die "could not read $CLOUD_DB.stars from the ${CLOUD_PREFIX}_CH service"

# An empty answer from a service that has always had rows is a fault upstream, not news that
# every star was withdrawn; a snapshot of nothing would hide every count on the site.
[ -s "$tmp/stars" ] || die "$CLOUD_DB.stars returned no rows; not recording an empty snapshot"

awk -F'\t' 'NR == FNR { keep[$1] = 1; next } ($1 in keep)' "$tmp/datasets" "$tmp/stars" > "$tmp/kept"
dropped=$(( $(wc -l < "$tmp/stars") - $(wc -l < "$tmp/kept") ))

# One now() for the whole snapshot, so a reader can select a snapshot by equality on time.
ch --query "
    INSERT INTO \`$DB\`.dataset_stars (time, dataset, stars)
    SELECT now(), dataset, stars FROM input('dataset String, stars UInt64')
    FORMAT TSV" < "$tmp/kept" || die "could not record the snapshot"

log "recorded $(ch_query "SELECT format('{} datasets, {} stars', count(), sum(stars))
    FROM \`$DB\`.dataset_stars WHERE time = (SELECT max(time) FROM \`$DB\`.dataset_stars)"),
skipped $dropped name(s) that are not datasets"
