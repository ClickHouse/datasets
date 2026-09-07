#!/usr/bin/env bash
# runner: machine
# cpu: 16
# memory: 64G
# disk: 100G
# mode: cron
# schedule: 0 8 * * 2
# timeout: 48h
# NDBC finalises a year into the historical archive during the following spring, and revises it after
# that, so the last two years are reloaded rather than appended - they are the only ones that change.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables
export NDBC_HIST NDBC_CONVERT="$DATASET_DIR/populate/ndbc_convert.py"
rm -f "$WORK_DIR/files.txt"          # the index gains a year every spring
ndbc_load_stations
this_year="$(date -u +%Y)"
for y in $(ndbc_file_list | awk '{print $2}' | sort -u); do
    if [ "$y" -lt $((this_year - 1)) ] \
       && [ "$(ch_query "SELECT count() > 0 FROM \`$DB\`.ndbc_observations WHERE toYear(time) = $y")" = 1 ]; then
        continue
    fi
    log "loading $y"
    s="$(create_staging ndbc_observations)"
    ndbc_load_year "$s" "$y"
    # A year that is being revised has to replace what is there, and without a partition key the only
    # way to do that is to rebuild the table around it.
    if [ "$(ch_query "SELECT count() > 0 FROM \`$DB\`.ndbc_observations WHERE toYear(time) = $y")" = 1 ]; then
        r=ndbc_observations_rebuild
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$r\`"
        ch_query "CREATE TABLE \`$DB\`.\`$r\` AS \`$DB\`.ndbc_observations"
        ch_query "INSERT INTO \`$DB\`.\`$r\` SELECT * FROM \`$DB\`.ndbc_observations WHERE toYear(time) != $y"
        ch_query "INSERT INTO \`$DB\`.\`$r\` SELECT * FROM \`$DB\`.\`$s\`"
        ch_query "DROP TABLE \`$DB\`.\`$s\`"
        replace_from_staging ndbc_observations "$r"
    else
        append_from_staging ndbc_observations "$s"
    fi
done
log "done: $(table_rows ndbc_observations) observations"
