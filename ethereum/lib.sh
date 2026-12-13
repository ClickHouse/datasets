# Ethereum from AWS Public Blockchain Data: s3://aws-public-blockchain/v1.0/eth/ (us-east-2,
# anonymous), six tables, one directory per UTC day - blocks/date=YYYY-MM-DD/ and so on - each
# holding one snappy Parquet file. MIT No Attribution; see README.md.
#
# The writer reads the Parquet straight from S3 with s3(..., NOSIGN); nothing is staged on local
# disk. Each source prefix is one table:
#
#   eth/blocks -> ethereum_blocks              eth/logs            -> ethereum_logs
#   eth/transactions -> ethereum_transactions  eth/token_transfers -> ethereum_token_transfers
#   eth/traces -> ethereum_traces              eth/contracts       -> ethereum_contracts
#
# A unit of work is (table, a run of consecutive days): days are grouped until the unit holds
# ETHEREUM_UNIT_BYTES of Parquet or ETHEREUM_UNIT_DAYS days - 2015-2016 are a few units, a recent
# unit of traces is about a week. A unit is inserted into a staging table of its own, compacted,
# checked day by day against the Parquet row counts, recorded in ethereum_days, and only then
# moved into the table. See ethereum_days.sql for why that order makes a crash harmless.
#
# The cycle - awsbc_sync, the engine at the bottom, shared with bitcoin/lib.sh - is the same for
# populate and update: recover interrupted units, list the six prefixes (about 25,000 objects),
# plan the complete days whose file list differs from the ledger's newest fingerprint, load.
#
# Traps in the source, each handled below:
#   - AWS writes each day once, between about 01:45 and 04:00 UTC the next morning, table by
#     table. A day is loaded once it is in the past; a table whose file is not there yet is
#     simply not listed, and the next run picks it up.
#   - The files carry a `date` column of their own as well as date= in the path, so hive
#     partitioning would add a second `date`. It is off on every read, and the file's date is
#     checked against the path's.
#   - Missing values are spelled three ways. Real NULLs (a trace's gas), empty strings (a
#     receipt_contract_address that is not a creation), and the string 'None' - Python's, leaked
#     from the exporter - for a contract creation's to_address, a top-level trace's
#     trace_address, a reward's transaction_hash, and the error, call_type and reward_type of the
#     traces that have none. All three become '' here (NULL where the column is Nullable).
#   - Columns come and go: total_difficulty is absent from the blocks AWS has written since
#     2024-04, base_fee_per_gas from 35 days of 2016, and from_address from the first eight days
#     of traces (all rewards). Parquet fills a column it cannot find with defaults in silence, so
#     every file's column list is checked first: a column we need must be there unless it is on
#     the optional list, and a column we do not know stops the load.
#   - `value` (wei, and token units) is a double in the source, as are the traces' gas columns.
#     The gas values are integers and become UInt64; value stays Float64 - the exact figure is
#     not anywhere in the source except, for tokens, in the Transfer log's data.
#   - 2026-06-20 of transactions is 21 files named transactions-<n>-<epoch>.snappy.parquet rather
#     than one part-*; 2017-06-01 of traces is two part files. A unit names its files, so any
#     number is fine.
#   - Past days are rewritten. After the bulk export of 2025-09-30, some 25 days have been
#     written again, mostly two to five days after the first time, but 2025-01-13 a year later
#     (on 2026-01-14). Every run lists the whole archive - it is cheap - so a rewrite of any day
#     is caught by its fingerprint; each table's ReplacingMergeTree takes the reload.

AWSBC_URL="${AWSBC_URL:-https://aws-public-blockchain.s3.us-east-2.amazonaws.com}"
AWSBC_PREFIX="v1.0/eth"
AWSBC_LEDGER="ethereum_days"
AWSBC_ALL_TABLES="ethereum_blocks ethereum_transactions ethereum_logs ethereum_token_transfers ethereum_traces ethereum_contracts"
# Units loading at once. Writer memory is shared with every other load; two is the default for a
# reason. A traces row group holds up to 7.3 million rows, the widest reads in the collection.
: "${ETHEREUM_JOBS:=2}"
: "${ETHEREUM_UNIT_BYTES:=16000000000}"
: "${ETHEREUM_UNIT_DAYS:=92}"
: "${ETHEREUM_THREADS:=4}"
: "${ETHEREUM_MAX_MEMORY:=24000000000}"
: "${ETHEREUM_MAX_FAILURES:=3}"
# For smoke tests only - the default is everything: ETHEREUM_FROM / ETHEREUM_TO (YYYY-MM-DD) and
# ETHEREUM_TABLES (a space-separated subset of AWSBC_ALL_TABLES).
: "${ETHEREUM_FROM:=}"
: "${ETHEREUM_TO:=}"
: "${ETHEREUM_TABLES:=$AWSBC_ALL_TABLES}"
# The archive had 4,014 to 4,139 days per table on 2026-11-28 (token_transfers starts in October
# 2015 and has 36 days without a file) and only grows.
AWSBC_MIN_DAYS=4000
# The engine below is shared word for word with bitcoin/lib.sh and reads only these names.
AWSBC_JOBS="$ETHEREUM_JOBS" AWSBC_UNIT_BYTES="$ETHEREUM_UNIT_BYTES" AWSBC_UNIT_DAYS="$ETHEREUM_UNIT_DAYS"
AWSBC_THREADS="$ETHEREUM_THREADS" AWSBC_MAX_MEMORY="$ETHEREUM_MAX_MEMORY" AWSBC_MAX_FAILURES="$ETHEREUM_MAX_FAILURES"
AWSBC_FROM="$ETHEREUM_FROM" AWSBC_TO="$ETHEREUM_TO" AWSBC_TABLES="$ETHEREUM_TABLES"

awsbc_source() {   # awsbc_source <table> -> the prefix under v1.0/eth/
    case "$1" in
        ethereum_blocks|ethereum_transactions|ethereum_logs|ethereum_token_transfers|ethereum_traces|ethereum_contracts)
            echo "${1#ethereum_}" ;;
        *) die "unknown table $1" ;;
    esac
}

# awsbc_block_rows <table> - rows per block the Parquet reader hands over. One row group of
# 2017-06-01's traces is 100,003 rows and 9.2 GiB uncompressed - 28,413 calls with inputs over
# 100 KB, up to a megabyte each - and the reader does not split it by bytes. Measured on that
# file with the SELECT below: 23.6 GB at the reader's default and 8,192 rows, 4.9 GB at 1,024.
# Elsewhere the largest row group is 2.1 GB (2016-10-03, the Shanghai DoS attack), and 1,024
# costs traces about half again in read CPU, which the writer's insert hides.
awsbc_block_rows() { case "$1" in ethereum_traces) echo 1024 ;; *) echo 8192 ;; esac; }

# The column paths each source has, as ParquetMetadata names them, and the ones allowed to be
# absent from a file. Measured over every file on 2026-11-28; the types never vary.
awsbc_known_columns() {
    case "$1" in
        blocks) echo "base_fee_per_gas date difficulty extra_data gas_limit gas_used hash last_modified logs_bloom miner nonce number parent_hash receipts_root sha3_uncles size state_root timestamp total_difficulty transaction_count transactions_root" ;;
        transactions) echo "block_hash block_number block_timestamp date from_address gas gas_price hash input last_modified max_fee_per_gas max_priority_fee_per_gas nonce receipt_contract_address receipt_cumulative_gas_used receipt_effective_gas_price receipt_gas_used receipt_status to_address transaction_index transaction_type value" ;;
        logs) echo "address block_hash block_number block_timestamp data date last_modified log_index topics.list.element transaction_hash transaction_index" ;;
        token_transfers) echo "block_hash block_number block_timestamp date from_address last_modified log_index to_address token_address transaction_hash value" ;;
        traces) echo "block_hash block_number block_timestamp call_type date error from_address gas gas_used input last_modified output reward_type status subtraces to_address trace_address trace_id trace_type transaction_hash transaction_index value" ;;
        contracts) echo "address block_hash block_number block_timestamp bytecode date last_modified" ;;
    esac
}
awsbc_optional_columns() {
    case "$1" in
        blocks) echo "base_fee_per_gas total_difficulty" ;;
        traces) echo "from_address" ;;
        *) echo "" ;;
    esac
}

# Every column read with an explicit type, all Nullable as the files declare them.
AWSBC_STRUCT_blocks="number Nullable(Int64), hash Nullable(String), parent_hash Nullable(String), timestamp Nullable(DateTime64(9, 'UTC')), miner Nullable(String), gas_limit Nullable(Int64), gas_used Nullable(Int64), base_fee_per_gas Nullable(Int64), transaction_count Nullable(Int64), size Nullable(Int64), difficulty Nullable(Float64), total_difficulty Nullable(Float64), nonce Nullable(String), extra_data Nullable(String), sha3_uncles Nullable(String), logs_bloom Nullable(String), transactions_root Nullable(String), state_root Nullable(String), receipts_root Nullable(String), date Nullable(String), last_modified Nullable(DateTime64(9, 'UTC'))"
AWSBC_STRUCT_transactions="hash Nullable(String), nonce Nullable(Int64), block_number Nullable(Int64), block_hash Nullable(String), transaction_index Nullable(Int64), from_address Nullable(String), to_address Nullable(String), value Nullable(Float64), gas Nullable(Int64), gas_price Nullable(Int64), input Nullable(String), receipt_cumulative_gas_used Nullable(Int64), receipt_gas_used Nullable(Int64), receipt_contract_address Nullable(String), receipt_status Nullable(Int64), receipt_effective_gas_price Nullable(Int64), transaction_type Nullable(Int64), max_fee_per_gas Nullable(Int64), max_priority_fee_per_gas Nullable(Int64), block_timestamp Nullable(DateTime64(9, 'UTC')), date Nullable(String), last_modified Nullable(DateTime64(9, 'UTC'))"
AWSBC_STRUCT_logs="address Nullable(String), topics Array(Nullable(String)), data Nullable(String), transaction_index Nullable(Int64), log_index Nullable(Int64), transaction_hash Nullable(String), block_number Nullable(Int64), block_hash Nullable(String), block_timestamp Nullable(DateTime64(9, 'UTC')), date Nullable(String), last_modified Nullable(DateTime64(9, 'UTC'))"
AWSBC_STRUCT_token_transfers="token_address Nullable(String), from_address Nullable(String), to_address Nullable(String), value Nullable(Float64), transaction_hash Nullable(String), log_index Nullable(Int64), block_number Nullable(Int64), block_hash Nullable(String), block_timestamp Nullable(DateTime64(9, 'UTC')), date Nullable(String), last_modified Nullable(DateTime64(9, 'UTC'))"
AWSBC_STRUCT_traces="block_number Nullable(Int64), transaction_hash Nullable(String), transaction_index Nullable(Int64), from_address Nullable(String), to_address Nullable(String), value Nullable(Float64), input Nullable(String), output Nullable(String), trace_type Nullable(String), call_type Nullable(String), reward_type Nullable(String), gas Nullable(Float64), gas_used Nullable(Float64), subtraces Nullable(Int64), trace_address Nullable(String), error Nullable(String), status Nullable(Int64), trace_id Nullable(String), block_hash Nullable(String), block_timestamp Nullable(DateTime64(9, 'UTC')), date Nullable(String), last_modified Nullable(DateTime64(9, 'UTC'))"
AWSBC_STRUCT_contracts="address Nullable(String), bytecode Nullable(String), block_number Nullable(Int64), block_hash Nullable(String), block_timestamp Nullable(DateTime64(9, 'UTC')), date Nullable(String), last_modified Nullable(DateTime64(9, 'UTC'))"

# The settings every read of the source carries. allow_missing_columns is on deliberately and only
# because awsbc_check_schema has already vouched for which columns may be missing.
AWSBC_READ_SETTINGS="use_hive_partitioning = 0, input_format_parquet_allow_missing_columns = 1"

# awsbc_s3 <source> <files: comma-separated paths relative to the source prefix> <format> [structure]
# A single file is named as it is: '{a}' with one alternative is not a glob, and is sent to S3
# with the braces in it.
awsbc_s3() {
    local src="$1" files="$2" fmt="$3" struct="${4:-}" path
    case "$files" in *,*) path="{$files}" ;; *) path="$files" ;; esac
    if [ -n "$struct" ]; then
        printf "s3('%s/%s/%s/%s', NOSIGN, '%s', '%s')" "$AWSBC_URL" "$AWSBC_PREFIX" "$src" "$path" "$fmt" "$(sed "s/'/\\\\'/g" <<<"$struct")"
    else
        printf "s3('%s/%s/%s/%s', NOSIGN, '%s')" "$AWSBC_URL" "$AWSBC_PREFIX" "$src" "$path" "$fmt"
    fi
}

# The check every SELECT folds into a column it always selects, so it cannot be pruned: the
# file's own date must be its directory's.
AWSBC_DATE_CHECK="throwIf(date IS NULL OR date != extract(_path, 'date=([0-9]{4}-[0-9]{2}-[0-9]{2})/'), 'a file whose date column is not its directory''s date')"

# awsbc_select <table> <files> - the SELECT producing the table's rows from those files. Column
# names match the table's exactly: Native matches by name and drops a name it does not know.
# ifNull(nullIf(x, 'None'), '') is the normalisation of missing values described at the top.
awsbc_select() {
    local t="$1" files="$2" src struct from
    src="$(awsbc_source "$t")"
    struct="AWSBC_STRUCT_$src"
    from="$(awsbc_s3 "$src" "$files" Parquet "${!struct}")"
    case "$t" in
        ethereum_blocks) cat <<SQL
SELECT
    toUInt32(assumeNotNull(number) + chk) AS number,
    assumeNotNull(hash) AS hash,
    assumeNotNull(parent_hash) AS parent_hash,
    toDateTime(assumeNotNull(timestamp), 'UTC') AS timestamp,
    toDate(assumeNotNull(date)) AS date,
    assumeNotNull(miner) AS miner,
    toUInt64(assumeNotNull(gas_limit)) AS gas_limit,
    toUInt64(assumeNotNull(gas_used)) AS gas_used,
    CAST(base_fee_per_gas AS Nullable(UInt64)) AS base_fee_per_gas,
    toUInt32(assumeNotNull(transaction_count)) AS transaction_count,
    toUInt32(assumeNotNull(size)) AS size,
    assumeNotNull(difficulty) AS difficulty,
    total_difficulty,
    ifNull(nonce, '') AS nonce,
    ifNull(extra_data, '') AS extra_data,
    ifNull(sha3_uncles, '') AS sha3_uncles,
    ifNull(logs_bloom, '') AS logs_bloom,
    ifNull(transactions_root, '') AS transactions_root,
    ifNull(state_root, '') AS state_root,
    ifNull(receipts_root, '') AS receipts_root,
    toDateTime64(assumeNotNull(last_modified), 6, 'UTC') AS last_modified
FROM (
    SELECT *, throwIf(number IS NULL OR hash IS NULL OR parent_hash IS NULL OR timestamp IS NULL
                      OR miner IS NULL OR gas_limit IS NULL OR gas_used IS NULL
                      OR transaction_count IS NULL OR size IS NULL OR difficulty IS NULL
                      OR last_modified IS NULL, 'a block with a NULL in a column that has none')
            + $AWSBC_DATE_CHECK AS chk
    FROM $from)
SQL
        ;;
        ethereum_transactions) cat <<SQL
SELECT
    assumeNotNull(from_address) AS from_address,
    toUInt64(assumeNotNull(nonce)) AS nonce,
    toUInt32(assumeNotNull(block_number) + chk) AS block_number,
    toUInt32(assumeNotNull(transaction_index)) AS transaction_index,
    assumeNotNull(hash) AS hash,
    ifNull(nullIf(to_address, 'None'), '') AS to_address,
    assumeNotNull(value) AS value,
    toUInt8(ifNull(transaction_type, 0)) AS transaction_type,
    toUInt64(assumeNotNull(gas)) AS gas,
    toUInt64(assumeNotNull(gas_price)) AS gas_price,
    toUInt64(ifNull(max_fee_per_gas, 0)) AS max_fee_per_gas,
    toUInt64(ifNull(max_priority_fee_per_gas, 0)) AS max_priority_fee_per_gas,
    toUInt8(assumeNotNull(receipt_status)) AS receipt_status,
    toUInt64(assumeNotNull(receipt_gas_used)) AS receipt_gas_used,
    toUInt64(assumeNotNull(receipt_cumulative_gas_used)) AS receipt_cumulative_gas_used,
    toUInt64(assumeNotNull(receipt_effective_gas_price)) AS receipt_effective_gas_price,
    ifNull(nullIf(receipt_contract_address, 'None'), '') AS receipt_contract_address,
    ifNull(nullIf(input, 'None'), '') AS input,
    assumeNotNull(block_hash) AS block_hash,
    toDateTime(assumeNotNull(block_timestamp), 'UTC') AS block_timestamp,
    toDate(assumeNotNull(date)) AS date,
    toDateTime64(assumeNotNull(last_modified), 6, 'UTC') AS last_modified
FROM (
    SELECT *, throwIf(hash IS NULL OR nonce IS NULL OR block_number IS NULL OR block_hash IS NULL
                      OR transaction_index IS NULL OR from_address IS NULL OR from_address = 'None'
                      OR value IS NULL OR value < 0 OR gas IS NULL OR gas_price IS NULL
                      OR receipt_status IS NULL OR receipt_gas_used IS NULL
                      OR receipt_cumulative_gas_used IS NULL OR receipt_effective_gas_price IS NULL
                      OR block_timestamp IS NULL OR last_modified IS NULL,
                      'a transaction with a NULL in a column that has none')
            + $AWSBC_DATE_CHECK AS chk
    FROM $from)
SQL
        ;;
        ethereum_logs) cat <<SQL
SELECT
    assumeNotNull(address) AS address,
    toUInt32(assumeNotNull(block_number) + chk) AS block_number,
    toUInt32(assumeNotNull(log_index)) AS log_index,
    assumeNotNull(transaction_hash) AS transaction_hash,
    toUInt32(assumeNotNull(transaction_index)) AS transaction_index,
    arrayMap(x -> assumeNotNull(x), topics) AS topics,
    ifNull(nullIf(data, 'None'), '') AS data,
    assumeNotNull(block_hash) AS block_hash,
    toDateTime(assumeNotNull(block_timestamp), 'UTC') AS block_timestamp,
    toDate(assumeNotNull(date)) AS date,
    toDateTime64(assumeNotNull(last_modified), 6, 'UTC') AS last_modified
FROM (
    SELECT *, throwIf(address IS NULL OR block_number IS NULL OR log_index IS NULL
                      OR transaction_hash IS NULL OR transaction_index IS NULL OR block_hash IS NULL
                      OR block_timestamp IS NULL OR last_modified IS NULL
                      OR arrayExists(x -> x IS NULL, topics) OR length(topics) > 4,
                      'a log with a NULL in a column that has none, or more than four topics')
            + $AWSBC_DATE_CHECK AS chk
    FROM $from)
SQL
        ;;
        ethereum_token_transfers) cat <<SQL
SELECT
    assumeNotNull(token_address) AS token_address,
    toUInt32(assumeNotNull(block_number) + chk) AS block_number,
    toUInt32(assumeNotNull(log_index)) AS log_index,
    assumeNotNull(from_address) AS from_address,
    assumeNotNull(to_address) AS to_address,
    assumeNotNull(value) AS value,
    assumeNotNull(transaction_hash) AS transaction_hash,
    assumeNotNull(block_hash) AS block_hash,
    toDateTime(assumeNotNull(block_timestamp), 'UTC') AS block_timestamp,
    toDate(assumeNotNull(date)) AS date,
    toDateTime64(assumeNotNull(last_modified), 6, 'UTC') AS last_modified
FROM (
    SELECT *, throwIf(token_address IS NULL OR block_number IS NULL OR log_index IS NULL
                      OR from_address IS NULL OR to_address IS NULL OR value IS NULL
                      OR transaction_hash IS NULL OR block_hash IS NULL
                      OR block_timestamp IS NULL OR last_modified IS NULL,
                      'a token transfer with a NULL in a column that has none')
            + $AWSBC_DATE_CHECK AS chk
    FROM $from)
SQL
        ;;
        ethereum_traces) cat <<SQL
SELECT
    ifNull(nullIf(to_address, 'None'), '') AS to_address,
    toUInt32(assumeNotNull(block_number) + chk) AS block_number,
    assumeNotNull(trace_id) AS trace_id,
    ifNull(nullIf(from_address, 'None'), '') AS from_address,
    ifNull(nullIf(transaction_hash, 'None'), '') AS transaction_hash,
    CAST(transaction_index AS Nullable(UInt32)) AS transaction_index,
    ifNull(nullIf(trace_address, 'None'), '') AS trace_address,
    assumeNotNull(trace_type) AS trace_type,
    ifNull(nullIf(call_type, 'None'), '') AS call_type,
    ifNull(nullIf(reward_type, 'None'), '') AS reward_type,
    ifNull(value, 0) AS value,
    toUInt8(assumeNotNull(status)) AS status,
    ifNull(nullIf(error, 'None'), '') AS error,
    CAST(gas AS Nullable(UInt64)) AS gas,
    CAST(gas_used AS Nullable(UInt64)) AS gas_used,
    toUInt32(ifNull(subtraces, 0)) AS subtraces,
    ifNull(nullIf(input, 'None'), '') AS input,
    ifNull(nullIf(output, 'None'), '') AS output,
    assumeNotNull(block_hash) AS block_hash,
    toDateTime(assumeNotNull(block_timestamp), 'UTC') AS block_timestamp,
    toDate(assumeNotNull(date)) AS date,
    toDateTime64(assumeNotNull(last_modified), 6, 'UTC') AS last_modified
FROM (
    SELECT *, throwIf(block_number IS NULL OR trace_id IS NULL OR trace_type IS NULL
                      OR status IS NULL OR block_hash IS NULL OR block_timestamp IS NULL
                      OR last_modified IS NULL OR value < 0,
                      'a trace with a NULL in a column that has none')
            + throwIf((transaction_index IS NULL) != (trace_type = 'reward'),
                      'a reward with a transaction, or a transaction trace without one')
            + throwIf(gas != round(gas) OR gas_used != round(gas_used) OR gas < 0 OR gas_used < 0,
                      'a gas figure that is not a whole number')
            + $AWSBC_DATE_CHECK AS chk
    FROM $from)
SQL
        ;;
        ethereum_contracts) cat <<SQL
SELECT
    assumeNotNull(address) AS address,
    toUInt32(assumeNotNull(block_number) + chk) AS block_number,
    ifNull(nullIf(bytecode, 'None'), '') AS bytecode,
    assumeNotNull(block_hash) AS block_hash,
    toDateTime(assumeNotNull(block_timestamp), 'UTC') AS block_timestamp,
    toDate(assumeNotNull(date)) AS date,
    toDateTime64(assumeNotNull(last_modified), 6, 'UTC') AS last_modified
FROM (
    SELECT *, throwIf(address IS NULL OR block_number IS NULL OR block_hash IS NULL
                      OR block_timestamp IS NULL OR last_modified IS NULL,
                      'a contract with a NULL in a column that has none')
            + $AWSBC_DATE_CHECK AS chk
    FROM $from)
SQL
        ;;
        *) die "unknown table $t" ;;
    esac
}

# awsbc_expected_sql <table> <files> - per day, the rows the source says the table should get:
# Parquet's own row count, from the footers, measured independently of the SELECT above.
awsbc_expected_sql() {
    local t="$1" files="$2"
    cat <<SQL
SELECT extract(_path, 'date=([0-9]{4}-[0-9]{2}-[0-9]{2})/') AS d, sum(num_rows)
FROM $(awsbc_s3 "$(awsbc_source "$t")" "$files" ParquetMetadata)
GROUP BY d ORDER BY d SETTINGS $AWSBC_READ_SETTINGS
SQL
}

################################################################################
# The engine: identical in bitcoin/lib.sh and ethereum/lib.sh. It reads the AWSBC_* settings
# and the awsbc_source / awsbc_known_columns / awsbc_optional_columns / awsbc_block_rows /
# awsbc_select / awsbc_expected_sql functions defined above, and nothing else of the dataset.
################################################################################

# awsbc_sources -> the source prefixes the selected tables read, one per line
awsbc_sources() {
    local t
    for t in $AWSBC_TABLES; do awsbc_source "$t"; done | sort -u
}

# awsbc_list <out.tsv> - every Parquet object under the selected sources:
#   source, day, file name, size, ETag, Last-Modified (epoch)
# One LIST per thousand objects and no GET; about a minute for the largest prefix.
awsbc_list() {
    local out="$1" src n floor
    : > "$out"
    for src in $(awsbc_sources); do
        ch_local --query "
            SELECT '$src', extract(_path, '/date=([0-9]{4}-[0-9]{2}-[0-9]{2})/'),
                   replaceRegexpOne(_path, '^.*/date=[^/]+/', ''), _size, replaceAll(_etag, '\"', ''),
                   toUnixTimestamp(_time)
            FROM s3('$AWSBC_URL/$AWSBC_PREFIX/$src/**', NOSIGN, 'One')
            WHERE _path LIKE '%.parquet'
            FORMAT TSV SETTINGS use_hive_partitioning = 0" > "$out.$src" \
            || die "listing $AWSBC_PREFIX/$src failed"
        # An empty or truncated listing plans as "nothing to load", which is how a refusing
        # source turns into a silently partial dataset. The archive only grows, so it must
        # list at least as many days as the floor and as the ledger already holds.
        n="$(cut -f2 "$out.$src" | sort -u | grep -c . || true)"
        floor="$(ch_query "SELECT uniqExact(date) FROM \`$DB\`.\`$AWSBC_LEDGER\`
                           WHERE \`table\` IN ($(for t in $AWSBC_TABLES; do [ "$(awsbc_source "$t")" = "$src" ] && printf "'%s'," "$t"; done | sed 's/,$//'))")" \
            || die "could not read $AWSBC_LEDGER"
        [ "$n" -ge "$AWSBC_MIN_DAYS" ] && [ "$n" -ge "${floor:-0}" ] \
            || die "$AWSBC_PREFIX/$src lists $n days, fewer than expected (floor $AWSBC_MIN_DAYS, ledger ${floor:-0}); refusing to plan from it"
        log "$AWSBC_PREFIX/$src: $(wc -l < "$out.$src") files over $n days"
        cat "$out.$src" >> "$out"; rm -f "$out.$src"
    done
}

# awsbc_ledger <out.tsv> - the newest fingerprint the ledger holds for every (table, day)
awsbc_ledger() {
    ch_query "SELECT \`table\`, toString(date), argMax(fingerprint, loaded_at)
              FROM \`$DB\`.\`$AWSBC_LEDGER\` GROUP BY \`table\`, date FORMAT TSV" > "$1"
}

# awsbc_pending <listing.tsv> <ledger.tsv> <age in days> - the (table, day) pairs of the selected
# tables that are complete - more than <age> days before today, and holding no per-block file -
# and whose fingerprint is not the newest the ledger has:
#   table, day, files, bytes, fingerprint, newest Last-Modified, comma-separated file paths
awsbc_pending() {
    local listing="$1" ledger="$2" age="$3" map t
    map="$(for t in $AWSBC_TABLES; do printf "('%s','%s')," "$t" "$(awsbc_source "$t")"; done | sed 's/,$//')"
    ch_local --query "
        WITH days AS (
            SELECT src, d, count() AS files, sum(size) AS bytes,
                   cityHash64(arrayStringConcat(arraySort(groupArray(concat(name, ':', toString(size), ':', etag))), '|')) AS fp,
                   max(mtime) AS mt,
                   arrayStringConcat(arraySort(groupArray(concat('date=', d, '/', name))), ',') AS paths,
                   countIf(match(name, '^[0-9]+\\\\.snappy\\\\.parquet\$')) AS block_files
            FROM file('$listing', TSV, 'src String, d String, name String, size UInt64, etag String, mtime UInt32')
            GROUP BY src, d)
        SELECT m.t, days.d, files, bytes, fp, mt, paths
        FROM days INNER JOIN (SELECT c1 AS t, c2 AS src FROM VALUES($map)) AS m ON m.src = days.src
        WHERE block_files = 0 AND toDate(days.d) < toDate(now(), 'UTC') - $age
          $( [ -z "$AWSBC_FROM" ] || echo "AND days.d >= '$AWSBC_FROM'" )
          $( [ -z "$AWSBC_TO" ] || echo "AND days.d <= '$AWSBC_TO'" )
          AND (m.t, days.d, fp) NOT IN (
              SELECT c1, c2, c3 FROM file('$ledger', TSV, 'c1 String, c2 String, c3 UInt64'))
        ORDER BY m.t, days.d
        FORMAT TSV"
}

# awsbc_plan <listing.tsv> <units dir> - the pending days of this run, grouped into units.
awsbc_plan() {
    local listing="$1" dir="$2" ledger="$WORK_DIR/ledger.tsv" pending="$WORK_DIR/pending.tsv"
    awsbc_ledger "$ledger" || die "could not read $AWSBC_LEDGER"
    awsbc_pending "$listing" "$ledger" 0 > "$pending" || die "planning failed"
    rm -rf "$dir"; mkdir -p "$dir"
    # Consecutive pending days of one table, until the unit holds AWSBC_UNIT_BYTES or
    # AWSBC_UNIT_DAYS. A rewritten day on its own is a unit of one.
    awk -F'\t' -v OFS='\t' -v dir="$dir" -v maxb="$AWSBC_UNIT_BYTES" -v maxd="$AWSBC_UNIT_DAYS" '
        function close_unit() {
            if (n == 0) return
            close(udir "/days.tsv"); print paths > (udir "/paths"); close(udir "/paths")
            print table > (udir "/table"); close(udir "/table")
            n = 0; b = 0; paths = ""
        }
        {
            if ($1 != table || (n > 0 && (b + $4 > maxb || n >= maxd))) close_unit()
            if (n == 0) { u++; udir = sprintf("%s/%06d", dir, u); system("mkdir -p " udir); table = $1 }
            print $2, $3, $4, $5, $6 > (udir "/days.tsv")
            paths = paths (paths == "" ? "" : ",") $7
            n++; b += $4
        }
        END { close_unit() }' "$pending"
    log "pending: $(awk -F'\t' '{print $1}' "$pending" | sort | uniq -c | awk '{printf "%s%s %s days", (NR > 1 ? ", " : ""), $2, $1}') - $(find "$dir" -mindepth 1 -maxdepth 1 -type d | wc -l) units"
}

# awsbc_recover - deals with the staging tables an interrupted run left behind, before anything
# is planned. A staging table the ledger names is a complete, verified unit whose move did not
# happen (or whose move happened and whose DROP did not): finish it. Any other is a half-built
# unit: drop it. See the ledger table's comment.
awsbc_recover() {
    local s t vouched rows
    for t in $AWSBC_ALL_TABLES; do
        for s in $(ch_query "SELECT name FROM system.tables WHERE database = '$DB'
                             AND name LIKE '${t}\\\\_stage\\\\_%' ORDER BY name"); do
            vouched="$(ch_query "SELECT count(), sum(rows) FROM \`$DB\`.\`$AWSBC_LEDGER\` WHERE staging = '$s' FORMAT TSV")" \
                || die "could not read $AWSBC_LEDGER"
            rows="$(ch_query "SELECT count() FROM \`$DB\`.\`$s\`")" || die "could not count $s"
            if [ "${vouched%%$'\t'*}" = 0 ]; then
                log "$s: left by an interrupted run before it was complete; dropping it"
                ch_query "DROP TABLE \`$DB\`.\`$s\` $DROP_LIMITS"
            elif [ "$rows" = 0 ]; then
                log "$s: already moved into $t; dropping the empty staging table"
                ch_query "DROP TABLE \`$DB\`.\`$s\` $DROP_LIMITS"
            elif [ "$rows" = "${vouched##*$'\t'}" ]; then
                log "$s: complete and recorded but not moved into $t; moving it now"
                append_from_staging "$t" "$s"
            else
                die "$s holds $rows rows but the ledger records ${vouched##*$'\t'} for it; leaving it for a human"
            fi
        done
    done
}

# awsbc_check_schema <source> <paths> - every file must have every column we read, except the
# optional ones, and no column we do not know. Reads only the Parquet footers.
awsbc_check_schema() {
    local src="$1" paths="$2" known optional required bad
    known="$(awsbc_known_columns "$src")"; optional=" $(awsbc_optional_columns "$src") "
    required="$(for c in $known; do [[ "$optional" == *" $c "* ]] || printf "'%s'," "$c"; done | sed 's/,$//')"
    known="$(for c in $known; do printf "'%s'," "$c"; done | sed 's/,$//')"
    bad="$(ch_local --query "
        SELECT _path, arrayFilter(x -> NOT has(cols, x), [$required]) AS missing,
               arrayFilter(x -> NOT has([$known], x), cols) AS unknown
        FROM (SELECT _path, arrayDistinct(arrayMap(c -> c.path, columns)) AS cols
              FROM $(awsbc_s3 "$src" "$paths" ParquetMetadata))
        WHERE notEmpty(missing) OR notEmpty(unknown)
        FORMAT TSV SETTINGS $AWSBC_READ_SETTINGS")" || { echo "could not read the Parquet footers"; return 1; }
    [ -z "$bad" ] || { echo "unexpected columns (file, missing, unknown): $bad"; return 1; }
}

# awsbc_fail <unit name> <message> [stop] - records a failed unit; stops the run on a refusal, on
# a failure that will only repeat, or once AWSBC_MAX_FAILURES units have failed.
awsbc_fail() {
    local name="$1" msg="$2" stop="${3:-0}"
    mkdir -p "$WORK_DIR/failed"; printf '%s\n' "$msg" > "$WORK_DIR/failed/$name"
    if [ "$stop" = 1 ] || [ "$(ls "$WORK_DIR/failed" | wc -l)" -ge "$AWSBC_MAX_FAILURES" ]; then
        touch "$WORK_DIR/stop"
        warn "unit $name failed and no more will start: $msg"
    else
        warn "unit $name failed; its days stay pending: $msg"
    fi
    return 1
}

# awsbc_unit <unit dir> - the --unit entry point. Under set -e an unguarded query that fails
# (the writer's total memory limit, exit 241, on 2026-12-11) ends the script before awsbc_fail
# runs, so xargs saw a failure and the parent reported "0 unit(s) failed" with nothing to say
# which unit or why. The trap records it; the unit's days stay pending as with any failure.
awsbc_unit() {
    AWSBC_UNIT="$1"
    trap 'rc=$?; if [ "$rc" != 0 ] && [ ! -e "$WORK_DIR/failed/$(basename "$AWSBC_UNIT")" ]; then
              mkdir -p "$WORK_DIR/failed"
              echo "$(cat "$AWSBC_UNIT/table" 2>/dev/null): exited with code $rc outside the checks: $(tail -c 300 "$AWSBC_UNIT/err" 2>/dev/null)" > "$WORK_DIR/failed/$(basename "$AWSBC_UNIT")"
              warn "unit $(basename "$AWSBC_UNIT") exited with code $rc; its days stay pending"
          fi
          [ "$rc" = 0 ] || log "exited with code $rc"' EXIT
    awsbc_load_unit "$AWSBC_UNIT"
}

# awsbc_load_unit <unit dir> - one table, a run of days: stage, check, record, move.
awsbc_load_unit() {
    local u="$1" name t src paths s qid err raw got expected dups now
    name="$(basename "$u")"
    [ ! -e "$WORK_DIR/stop" ] || return 0
    t="$(cat "$u/table")"; src="$(awsbc_source "$t")"; paths="$(cat "$u/paths")"
    s="${t}_stage_$(head -1 "$u/days.tsv" | cut -f1 | tr -d -)_${AWSBC_RUN_ID}"
    qid="$s"

    err="$(awsbc_check_schema "$src" "$paths" 2>&1)" || { awsbc_fail "$name" "$t: $err" 1; return 1; }
    ch_local --query "$(awsbc_expected_sql "$t" "$paths")" > "$u/expected.tsv" 2> "$u/err" \
        || { awsbc_fail "$name" "$t: could not count the source rows: $(head -c 300 "$u/err")"; return 1; }

    create_staging "$t" "$s" >/dev/null
    # Merges stay off until the counts are taken, and optimize_on_insert is off, so the per-day
    # counts below are the raw insert: a ReplacingMergeTree merge - or, with optimize_on_insert
    # on (the default), the insert itself, within one block - would already be collapsing any
    # duplicate the source carries. ethereum_contracts 2017-02-14 has one row twice in one file.
    # The reader hands over blocks of awsbc_block_rows rows rather than its default 65,409 - see
    # ethereum/lib.sh for the row group that needs it.
    ch_query "SYSTEM STOP MERGES \`$DB\`.\`$s\`"
    if ! ch --query_id "$qid" --max_query_size 16777216 --query "
            INSERT INTO \`$DB\`.\`$s\` $(awsbc_select "$t" "$paths")
            SETTINGS $AWSBC_READ_SETTINGS, max_threads = $AWSBC_THREADS, max_insert_threads = 2, optimize_on_insert = 0,
                     input_format_parquet_max_block_size = $(awsbc_block_rows "$t"),
                     min_insert_block_size_rows = 4000000, min_insert_block_size_bytes = 536870912,
                     max_memory_usage = $AWSBC_MAX_MEMORY, s3_max_single_read_retries = 10" \
            </dev/null 2> "$u/err"; then
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\` $DROP_LIMITS" || true
        case "$(cat "$u/err")" in
            *AccessDenied*|*"Access Denied"*|*"HTTP status code: 403"*|*SlowDown*|*"HTTP status code: 503"*)
                awsbc_fail "$name" "$t: the source refused: $(head -c 300 "$u/err")" 1 ;;
            *FUNCTION_THROW_IF_VALUE_IS_NON_ZERO*)
                awsbc_fail "$name" "$t: a check on the data failed, which will repeat: $(grep -o 'DB::Exception: [^(]*' "$u/err" | head -1)" 1 ;;
            *)  awsbc_fail "$name" "$t: insert failed: $(head -c 300 "$u/err")" ;;
        esac
        return 1
    fi

    # Raw per-day counts against the source's own; then compaction, which is also where the
    # ReplacingMergeTree drops a duplicate.
    ch_query "SELECT toString(date), count() FROM \`$DB\`.\`$s\` GROUP BY date ORDER BY date FORMAT TSV" > "$u/raw.tsv"
    raw="$(awk -F'\t' 'FILENAME == ARGV[1] {e[$1] = $2; next}
                       FILENAME == ARGV[2] {g[$1] = $2; next}
                       {d[$1] = 1}
                       END {for (x in g) if (!(x in d)) {print "rows dated " x ", outside the unit"; exit}
                            for (x in d) if (e[x] + 0 != g[x] + 0) {print x ": " g[x] + 0 " rows, the source says " e[x] + 0; exit}}' \
               "$u/expected.tsv" "$u/raw.tsv" "$u/days.tsv")"
    if [ -n "$raw" ]; then
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\` $DROP_LIMITS" || true
        awsbc_fail "$name" "$t: staged rows disagree with the source: $raw" 1
        return 1
    fi
    compact_staging "$s"
    # What the table will hold once merged is the count FINAL, not count(): compact_staging leaves
    # up to COMPACT_STAGING_MAX_PARTS parts unmerged, or gives up on the memory limit, and a
    # duplicate split across two parts is still counted twice. The ledger used to record that
    # count, so ethereum_contracts fell 53,046 rows short of its ledger once the table merged
    # (2023-11-08 has every row twice in the source). When the source repeats rows, the staging
    # table is rebuilt from its FINAL, so what is moved is exactly what is recorded.
    ch_query "SELECT toString(date), count() FROM \`$DB\`.\`$s\` FINAL GROUP BY date ORDER BY date FORMAT TSV" > "$u/got.tsv"
    dups="$(( $(awk -F'\t' '{s += $2} END {print s + 0}' "$u/raw.tsv") - $(awk -F'\t' '{s += $2} END {print s + 0}' "$u/got.tsv") ))"
    if [ "$dups" != 0 ]; then
        warn "$t: the source repeats $dups rows within $(head -1 "$u/days.tsv" | cut -f1)..$(tail -1 "$u/days.tsv" | cut -f1); kept once"
        # The rebuilt table is named like a unit's staging table, so a crash here leaves only
        # tables nobody vouches for, which awsbc_recover drops; the days stay pending.
        create_staging "$t" "${s}_d" >/dev/null
        ch_query "SYSTEM STOP MERGES \`$DB\`.\`${s}_d\`"
        ch_query "INSERT INTO \`$DB\`.\`${s}_d\` SELECT * FROM \`$DB\`.\`$s\` FINAL
                  SETTINGS max_insert_threads = 2, max_memory_usage = $AWSBC_MAX_MEMORY"
        ch_query "DROP TABLE \`$DB\`.\`$s\` $DROP_LIMITS"
        ch_query "RENAME TABLE \`$DB\`.\`${s}_d\` TO \`$DB\`.\`$s\`"
        ch_query "SELECT toString(date), count() FROM \`$DB\`.\`$s\` GROUP BY date ORDER BY date FORMAT TSV" > "$u/dedup.tsv"
        cmp -s "$u/got.tsv" "$u/dedup.tsv" || {
            ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\` $DROP_LIMITS" || true
            awsbc_fail "$name" "$t: the deduplicated staging table does not hold the FINAL count"; return 1; }
    fi

    # The ledger row vouches for the staging table; only then is it moved. A crash between the
    # two is finished by awsbc_recover.
    now="$(date -u '+%F %T.%3N')"
    awk -F'\t' -v OFS='\t' -v t="$t" -v s="$s" -v now="$now" '
        FILENAME == ARGV[1] {g[$1] = $2; next}
        {print t, $1, $2, $3, $4, $5, g[$1] + 0, s, now}' \
        "$u/got.tsv" "$u/days.tsv" > "$u/ledger.tsv"
    ch --query "INSERT INTO \`$DB\`.\`$AWSBC_LEDGER\` (\`table\`, date, files, bytes, fingerprint, source_modified, rows, staging, loaded_at) FORMAT TSV" \
        < "$u/ledger.tsv" \
        || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\` $DROP_LIMITS" || true
             awsbc_fail "$name" "$t: the ledger rows did not land; the unit was dropped and stays pending"; return 1; }
    append_from_staging "$t" "$s" \
        || { awsbc_fail "$name" "$t: the move into the table failed; the next run finishes it from $s"; return 1; }
    log "$t $(head -1 "$u/days.tsv" | cut -f1)..$(tail -1 "$u/days.tsv" | cut -f1): $(wc -l < "$u/days.tsv") days, $(printf "%'d" "$(awk -F'\t' '{s += $2} END {print s + 0}' "$u/got.tsv")") rows"
    rm -rf "$u"
}

# awsbc_sync <script path> - the whole cycle; the script is re-entered with --unit for each unit.
awsbc_sync() {
    local script="$1" units="$WORK_DIR/units" total failed=0
    awsbc_recover
    awsbc_list "$WORK_DIR/listing.tsv"
    awsbc_plan "$WORK_DIR/listing.tsv" "$units"
    rm -rf "$WORK_DIR/failed" "$WORK_DIR/stop"
    total="$(find "$units" -mindepth 1 -maxdepth 1 -type d | wc -l)"
    if [ "$total" = 0 ]; then log "nothing to load"; return 0; fi
    AWSBC_RUN_ID="$(date -u +%s)"; export AWSBC_RUN_ID
    log "$total units to load, $AWSBC_JOBS at a time"
    find "$units" -mindepth 1 -maxdepth 1 -type d | sort \
        | DATASETS_NO_LOCK=1 xargs -P "$AWSBC_JOBS" -L1 "$script" --unit || failed=1
    [ ! -e "$WORK_DIR/stop" ] || die "stopped: $(cat "$WORK_DIR"/failed/* 2>/dev/null | head -3 | tr '\n' ' ')
     What is recorded in $AWSBC_LEDGER is complete, and a re-run carries on from there."
    [ "$failed" = 0 ] || die "$(ls "$WORK_DIR/failed" 2>/dev/null | wc -l) unit(s) failed; their days stay pending for the next run"
}
