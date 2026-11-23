#!/usr/bin/env bash
# Appends a snapshot of every table to datasets.table_stats: when rows last arrived, and its size.
#
#   lib/record-stats.sh
#
# Scheduled hourly by lib/cron.sh. The table is published with the collection (see
# infra/writer/table_stats.sql), which is the point: it is how a reader - the website among
# them - learns how current a dataset is without any access to the writer.
#
# Every table the repository defines is included, whatever DATASETS_CRON_DATASETS says. A static
# dataset is never scheduled, and it is exactly the one whose "loaded 56 days ago" a reader needs
# in order to know it is not being kept up.
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
load_config
DATASET=table_stats

# On the monitoring disk, beside datasets.monitoring: neither belongs to a dataset.
DATASET=monitoring create_table "$REPO_ROOT/infra/writer/table_stats.sql"

# Which dataset each table belongs to is a fact of the repository, not of the server: the
# directory whose .sql file defines it. Dictionaries are not tables and have no parts.
list_tables() {
    local f
    for f in "$REPO_ROOT"/*/*.sql; do
        grep -q '^ATTACH TABLE ' "$f" || continue
        printf '%s\t%s\n' "$(basename "$(dirname "$f")")" "$(basename "$f" .sql)"
    done
}

# Why part_log and not system.parts.modification_time, and what the cap at log_start means: see
# the last_update column in infra/writer/table_stats.sql. One now() for the whole snapshot, so a
# reader can select a snapshot by equality on time.
list_tables | ch --query "
    INSERT INTO \`$DB\`.table_stats (time, dataset, table, last_update, rows, bytes, bytes_uncompressed)
    WITH
        now() AS at,
        (SELECT min(event_time) FROM system.part_log) AS log_start,
        inserts AS (SELECT table, max(event_time) AS at FROM system.part_log
                    WHERE database = '$DB' AND event_type = 'NewPart' AND error = 0
                    GROUP BY table),
        written AS (SELECT table, max(modification_time) AS at FROM system.parts
                    WHERE database = '$DB' AND active GROUP BY table)
    SELECT at, i.dataset, i.table,
           if(w.at = 0, toDateTime(0),
              if(n.at > 0, n.at, ifNull(least(w.at, log_start), w.at))),
           ifNull(t.total_rows, 0), ifNull(t.total_bytes, 0), ifNull(t.total_bytes_uncompressed, 0)
    FROM input('dataset String, table String') AS i
    INNER JOIN system.tables AS t ON t.database = '$DB' AND t.name = i.table
    LEFT JOIN written AS w ON w.table = i.table
    LEFT JOIN inserts AS n ON n.table = i.table
    FORMAT TSV" || die "could not record the snapshot"

log "recorded $(ch_query "SELECT count() FROM \`$DB\`.table_stats
    WHERE time = (SELECT max(time) FROM \`$DB\`.table_stats)") tables"
