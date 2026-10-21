#!/usr/bin/env bash
# Rebuild a table without its PARTITION BY, keeping the data where it is.
#
#   lib/unpartition.sh <dataset> <table>
#
# Changing a partition key needs a new table, but NOT a new download: the rows are already on the
# disk and ClickHouse can copy them server-side. This creates the table from the dataset's own
# (already edited) .sql under a temporary name, INSERT ... SELECTs into it, drops the original and
# renames. One pass over the data, no network.
#
# THE UUID CHANGES, and the .sql is rewritten to match. A table's UUID is fixed at creation and
# the original holds the canonical one until it is dropped, so preserving it would mean copying
# twice - out to a temporary table and back again. Nothing in the repository depends on the UUID
# being the uuid-v5 of the table name (lib/table-uuid.sh is an authoring convenience and
# lib/publish.sh reads only the database's UUID), so one pass and a rewritten .sql is the better
# trade. The .sql records the new UUID, which is what makes the ATTACH statement correct
# everywhere it matters.
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
load_config

# THE WHOLE BODY IS A FUNCTION, AND IT IS CALLED AT THE END OF THE FILE.
#
# bash reads a script incrementally, by byte offset, while it runs it. Editing this file during a
# migration therefore shifts the ground under the running copy: it resumes at whatever now sits at
# its saved offset, usually mid-line. On 2026-10-18 that killed an rbn_spots migration 56 minutes
# in, with "line 57: e: command not found", after the copy had already succeeded. A function
# definition has to be parsed in full before it can be called, so by the time any of this runs
# bash has read to the end of the file and an edit cannot reach it.
main() {
    dataset="${1:?usage: lib/unpartition.sh <dataset> <table>}"
    table="${2:?usage: lib/unpartition.sh <dataset> <table>}"
    sql="$REPO_ROOT/$dataset/$table.sql"
    [ -f "$sql" ] || die "no such table definition: $sql"

    # The .sql is the target state, so it must already describe an unpartitioned table. No table here
    # writes PARTITION BY at all - an omitted clause and PARTITION BY tuple() build the same thing -
    # so any PARTITION BY line left in the file means it has not been edited yet.
    grep -q "^PARTITION BY" "$sql" && die "$table.sql still has a PARTITION BY; remove it first"

    existing="$(ch_query "SELECT partition_key FROM system.tables WHERE database = '$DB' AND name = '$table'")"
    if [ -z "$existing" ]; then
        log "$table does not exist; nothing to migrate"
        exit 0
    fi
    # Both spellings mean unpartitioned: system.tables reports '' for a table created without the
    # clause and 'tuple()' for one created with it. Testing only for '' calls the second one
    # partitioned and copies sixteen billion rows to no purpose.
    case "$(printf '%s' "$existing" | tr -d '[:space:]')" in
        ""|"tuple()") log "$table is already unpartitioned"; exit 0 ;;
    esac

    rows_before="$(ch_query "SELECT count() FROM \`$DB\`.\`$table\`")"
    log "$table: $(printf "%'d" "$rows_before") rows, partitioned by $existing"

    tmp="${table}__unpart"
    new_uuid="$(uuidgen)"
    ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$tmp\` SYNC"
    # The edited .sql, renamed and given a fresh UUID - then through the same substitutions
    # create_table applies, because `disk = 'datasets'` in a .sql is a placeholder for the dataset's
    # own disk and piping the file straight at the server asks for a disk that does not exist.
    DATASET="$dataset" sed -E \
        -e "s/^ATTACH TABLE datasets\.$table UUID '[0-9a-f-]*'/ATTACH TABLE datasets.$tmp UUID '$new_uuid'/" \
        -e "s/^ATTACH TABLE datasets\./ATTACH TABLE \`$DB\`./" \
        -e "s/'datasets\.([a-z0-9_]+)'/'$DB.\1'/g" \
        -e "s/disk = 'datasets'/disk = '$dataset'/" \
        "$sql" | ch_multi || die "$table: could not create $tmp"

    log "$table: copying into $tmp"
    ch_query "INSERT INTO \`$DB\`.\`$tmp\` SELECT * FROM \`$DB\`.\`$table\`" \
        --max_execution_time 0 --max_insert_threads 8 || die "$table: the copy failed"

    rows_after="$(ch_query "SELECT count() FROM \`$DB\`.\`$tmp\`")"
    if [ "$rows_after" != "$rows_before" ]; then
        warn "$table: copied $rows_after of $rows_before rows; leaving both tables in place"
        exit 1
    fi
    log "$table: $(printf "%'d" "$rows_after") rows copied, swapping"

    # max_table_size_to_drop = 0 means no limit, and without it the server refuses: the guard
    # defaults to 50 GB and the tables worth unpartitioning are the ones past it. wspr_spots is
    # 81.57 GiB, so the swap failed after all 11,355,243,459 rows had already been copied,
    # leaving two full copies on the disk.
    ch_query "DROP TABLE \`$DB\`.\`$table\` SYNC SETTINGS max_table_size_to_drop = 0" \
        || die "$table: could not drop the original"
    ch_query "RENAME TABLE \`$DB\`.\`$tmp\` TO \`$DB\`.\`$table\`" || die "$table: could not rename"

    # Record the new UUID so the .sql recreates exactly this table.
    sed -i -E "s/^(ATTACH TABLE datasets\.$table UUID ')[0-9a-f-]+(')/\1$new_uuid\2/" "$sql"
    log "$table: done, now unpartitioned, UUID $new_uuid recorded in $dataset/$table.sql"
}

main "$@"
