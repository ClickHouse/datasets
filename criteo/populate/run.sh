#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 48h
# Loads the 24 daily files of the Criteo 1 TB click logs, one partition per day (resumable:
# days already present in the table are skipped).
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
ensure_prereqs clickhouse
create_tables
BASE="${CRITEO_BASE_URL:-https://storage.googleapis.com/criteo-cail-datasets}"
COLS="label UInt8, $(seq -f 'int%g String' 1 13 | paste -sd,), $(seq -f 'cat%g String' 1 26 | paste -sd,)"
SELECT_CATS="$(seq -f 'reinterpretAsUInt32(unhex(cat%g)) AS icat%g' 1 26 | paste -sd,)"
SELECT_INTS="$(seq -f 'toInt32OrZero(int%g) AS int%g' 1 13 | paste -sd,)"
for day in $(seq 0 23); do
    d="$(sql_scalar "toDate('2000-01-01') + $day")"
    if [ "$(ch_query "SELECT count() FROM system.parts WHERE database = '$DB' AND table = 'criteo' AND active AND partition = '$d'")" != 0 ]; then
        log "day $day ($d) already loaded"; continue
    fi
    log "loading day $day -> partition $d"
    ch_query "INSERT INTO \`$DB\`.criteo
        SELECT toDate('$d') AS date, label AS clicked, $SELECT_INTS, $SELECT_CATS
        FROM url('$BASE/day_$day.gz', 'TSV', '$COLS')
        SETTINGS input_format_tsv_empty_as_default = 1, max_insert_threads = 8, input_format_parallel_parsing = 1"
done
log "done: $(table_rows criteo) rows"
