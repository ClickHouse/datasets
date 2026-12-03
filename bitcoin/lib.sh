# Bitcoin from AWS Public Blockchain Data: s3://aws-public-blockchain/v1.0/btc/ (us-east-2,
# anonymous), one directory per UTC day - blocks/date=YYYY-MM-DD/ and transactions/date=.../ -
# each holding one snappy Parquet file. MIT No Attribution; see README.md.
#
# The writer reads the Parquet straight from S3 with s3(..., NOSIGN); nothing is staged on local
# disk. One source day becomes rows of up to four tables:
#
#   btc/blocks        -> bitcoin_blocks
#   btc/transactions  -> bitcoin_transactions (one row per transaction, without the arrays)
#                        bitcoin_inputs       (ARRAY JOIN inputs)
#                        bitcoin_outputs      (ARRAY JOIN outputs)
#
# Each table is loaded on its own, so a unit of work is (table, a run of consecutive days): days
# are grouped until the unit holds BITCOIN_UNIT_BYTES of Parquet or BITCOIN_UNIT_DAYS days, which
# makes 2009-2012 a few units and a recent unit about a month. A unit is inserted into a staging
# table of its own, compacted, checked day by day against the source's own row counts, recorded
# in bitcoin_days, and only then moved into the table. See bitcoin_days.sql for why that order
# makes a crash harmless.
#
# The cycle - awsbc_sync - is the same for populate and update:
#   1. recover: finish or drop the staging tables an interrupted run left behind;
#   2. list:    every object under the two prefixes (a minute; about 13,000 objects);
#   3. plan:    the complete days whose file list differs from the ledger's newest fingerprint -
#               new days, and the past days AWS has rewritten since;
#   4. load:    the units, BITCOIN_JOBS at a time.
#
# Traps in the source, each handled below:
#   - Today's partition is not a day yet. AWS writes one file per block ("977869.snappy.parquet")
#     as blocks arrive and replaces them around 00:35 UTC with the day's single part-* file. A day
#     is loaded only once it is in the past and holds no per-block file.
#   - The files carry a `date` column of their own as well as date= in the path, so hive
#     partitioning would add a second `date`. It is off on every read (use_hive_partitioning = 0),
#     and the file's date is checked against the path's.
#   - Columns come and go. The genesis day has no previousblockhash; the 255 days of 2009 with no
#     ordinary transaction have no inputs, fee or input_value at all; output addresses are absent
#     from some early files; txinwitness starts 2017-08-24. Parquet fills a column it cannot find
#     with defaults in silence (input_format_parquet_allow_missing_columns), so before a unit is
#     read every file's column list is checked: each column it needs must be there unless it is on
#     the optional list, and a column we do not know - a schema change that would otherwise be
#     dropped without a word - stops the load.
#   - Amounts are floating-point BTC. 21 million BTC is 2.1e15 satoshis, inside a double's 2^53
#     exact integers, so value x 1e8 rounds back to the satoshi amount it came from.
#   - Days arrive late and are rewritten. After the bulk export of 2026-02-18, 2026-04-20 to
#     2026-05-24 all appeared together on 2026-05-26, and 2026-09-16's transactions were written
#     again three weeks later. Every run lists the whole archive - it is cheap - so any late or
#     rewritten day is caught by its fingerprint; the table's ReplacingMergeTree takes a reload.

AWSBC_URL="${AWSBC_URL:-https://aws-public-blockchain.s3.us-east-2.amazonaws.com}"
AWSBC_PREFIX="v1.0/btc"
AWSBC_LEDGER="bitcoin_days"
AWSBC_ALL_TABLES="bitcoin_blocks bitcoin_transactions bitcoin_inputs bitcoin_outputs"
# Units loading at once. Writer memory is shared with every other load (see README "The writer and
# the machine"); two is the default for a reason.
: "${BITCOIN_JOBS:=2}"
: "${BITCOIN_UNIT_BYTES:=16000000000}"
: "${BITCOIN_UNIT_DAYS:=92}"
# Read threads per insert, and the per-insert memory cap. A row group of transactions is ~190,000
# rows and ~160 MB uncompressed; inputs with their witness data are the widest rows.
: "${BITCOIN_THREADS:=4}"
: "${BITCOIN_MAX_MEMORY:=20000000000}"
: "${BITCOIN_MAX_FAILURES:=3}"
# For smoke tests only - the default is everything: BITCOIN_FROM / BITCOIN_TO (YYYY-MM-DD) and
# BITCOIN_TABLES (a space-separated subset of AWSBC_ALL_TABLES).
: "${BITCOIN_FROM:=}"
: "${BITCOIN_TO:=}"
: "${BITCOIN_TABLES:=$AWSBC_ALL_TABLES}"
# The archive had 6,534 days on 2026-11-28 and only grows. A listing below this is a refusing or
# truncated listing, not a smaller blockchain.
AWSBC_MIN_DAYS=6500
# The engine below is shared word for word with ethereum/lib.sh and reads only these names.
AWSBC_JOBS="$BITCOIN_JOBS" AWSBC_UNIT_BYTES="$BITCOIN_UNIT_BYTES" AWSBC_UNIT_DAYS="$BITCOIN_UNIT_DAYS"
AWSBC_THREADS="$BITCOIN_THREADS" AWSBC_MAX_MEMORY="$BITCOIN_MAX_MEMORY" AWSBC_MAX_FAILURES="$BITCOIN_MAX_FAILURES"
AWSBC_FROM="$BITCOIN_FROM" AWSBC_TO="$BITCOIN_TO" AWSBC_TABLES="$BITCOIN_TABLES"

awsbc_source() {   # awsbc_source <table> -> blocks | transactions
    case "$1" in
        bitcoin_blocks) echo blocks ;;
        bitcoin_transactions|bitcoin_inputs|bitcoin_outputs) echo transactions ;;
        *) die "unknown table $1" ;;
    esac
}

# awsbc_block_rows <table> - rows per block the Parquet reader hands over. A transactions row
# group is ~190,000 rows and ~160 MB, so blocks of 8,192 rows are small.
awsbc_block_rows() { echo 8192; }

# The column paths each source has, as ParquetMetadata names them, and the ones allowed to be
# absent from a file. Measured over every file on 2026-11-28; the types never vary.
awsbc_known_columns() {
    case "$1" in
        blocks) echo "bits chainwork coinbase_param date difficulty hash last_modified mediantime merkle_root nonce number previousblockhash size stripped_size timestamp transaction_count version weight" ;;
        transactions) echo "block_hash block_number block_timestamp date fee hash index input_count input_value inputs.list.element.address inputs.list.element.index inputs.list.element.required_signatures inputs.list.element.script_asm inputs.list.element.script_hex inputs.list.element.sequence inputs.list.element.spent_output_index inputs.list.element.spent_transaction_hash inputs.list.element.txinwitness.list.element inputs.list.element.type inputs.list.element.value is_coinbase last_modified lock_time output_count output_value outputs.list.element.address outputs.list.element.index outputs.list.element.required_signatures outputs.list.element.script_asm outputs.list.element.script_hex outputs.list.element.type outputs.list.element.value size txid version virtual_size" ;;
    esac
}
awsbc_optional_columns() {
    case "$1" in
        blocks) echo "previousblockhash" ;;
        # A day of nothing but coinbase transactions has no inputs at all, and so no fee or
        # input_value; the checks in the SELECT make sure that is what an absence means.
        transactions) echo "fee input_value inputs.list.element.address inputs.list.element.index inputs.list.element.required_signatures inputs.list.element.script_asm inputs.list.element.script_hex inputs.list.element.sequence inputs.list.element.spent_output_index inputs.list.element.spent_transaction_hash inputs.list.element.txinwitness.list.element inputs.list.element.type inputs.list.element.value outputs.list.element.address" ;;
    esac
}

# Every column read with an explicit type, all Nullable as the files declare them; the SELECTs
# decide what a NULL means.
AWSBC_BLOCKS_STRUCT="hash Nullable(String), number Nullable(Int64), timestamp Nullable(DateTime64(9, 'UTC')), mediantime Nullable(DateTime64(9, 'UTC')), previousblockhash Nullable(String), merkle_root Nullable(String), version Nullable(Int64), nonce Nullable(Int64), bits Nullable(String), difficulty Nullable(Float64), chainwork Nullable(String), size Nullable(Int64), stripped_size Nullable(Int64), weight Nullable(Int64), transaction_count Nullable(Int64), coinbase_param Nullable(String), date Nullable(String), last_modified Nullable(DateTime64(9, 'UTC'))"
AWSBC_TX_STRUCT="txid Nullable(String), hash Nullable(String), version Nullable(Int64), size Nullable(Int64), virtual_size Nullable(Int64), lock_time Nullable(Int64), block_hash Nullable(String), block_number Nullable(Int64), block_timestamp Nullable(DateTime64(9, 'UTC')), index Nullable(Int64), input_count Nullable(Int64), output_count Nullable(Int64), is_coinbase Nullable(Bool), input_value Nullable(Float64), output_value Nullable(Float64), fee Nullable(Float64), date Nullable(String), last_modified Nullable(DateTime64(9, 'UTC')), inputs Array(Tuple(address Nullable(String), index Nullable(Int64), required_signatures Nullable(Int64), script_asm Nullable(String), script_hex Nullable(String), sequence Nullable(Int64), spent_output_index Nullable(Int64), spent_transaction_hash Nullable(String), txinwitness Array(Nullable(String)), type Nullable(String), value Nullable(Float64))), outputs Array(Tuple(address Nullable(String), index Nullable(Int64), required_signatures Nullable(Int64), script_asm Nullable(String), script_hex Nullable(String), type Nullable(String), value Nullable(Float64)))"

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

# awsbc_select <table> <files> - the SELECT producing the table's rows from those files. Column
# names match the table's exactly: Native matches by name and drops a name it does not know.
#
# `chk` is a throwIf folded into a column that is always selected, so the optimiser cannot prune it:
# a NULL where the chain has no NULLs, or a file whose own date is not its directory's, fails the
# unit rather than becoming a zero.
#
# The one NULL tolerated: `fee` on an ordinary transaction, which is then input_value - output_value.
# The source left it NULL for a few thousand transactions written in one burst on each of
# 2026-06-24, 07-02, 08-16 and 08-24, with input_value present; over the 2.7 M other ordinary
# transactions of those days the source's fee equals input_value - output_value exactly.
awsbc_select() {
    local t="$1" files="$2"
    case "$t" in
        bitcoin_blocks) cat <<SQL
SELECT
    toUInt32(assumeNotNull(number) + chk) AS number,
    assumeNotNull(hash) AS hash,
    toDateTime(assumeNotNull(timestamp), 'UTC') AS timestamp,
    toDateTime(assumeNotNull(mediantime), 'UTC') AS mediantime,
    toDate(assumeNotNull(date)) AS date,
    ifNull(previousblockhash, '') AS previousblockhash,
    assumeNotNull(merkle_root) AS merkle_root,
    assumeNotNull(version) AS version,
    toUInt32(assumeNotNull(nonce)) AS nonce,
    assumeNotNull(bits) AS bits,
    assumeNotNull(difficulty) AS difficulty,
    assumeNotNull(chainwork) AS chainwork,
    toUInt32(assumeNotNull(size)) AS size,
    toUInt32(assumeNotNull(stripped_size)) AS stripped_size,
    toUInt32(assumeNotNull(weight)) AS weight,
    toUInt32(assumeNotNull(transaction_count)) AS transaction_count,
    ifNull(coinbase_param, '') AS coinbase_param,
    toDateTime64(assumeNotNull(last_modified), 6, 'UTC') AS last_modified
FROM (
    SELECT *, throwIf(number IS NULL OR hash IS NULL OR timestamp IS NULL OR mediantime IS NULL
                      OR merkle_root IS NULL OR version IS NULL OR nonce IS NULL OR bits IS NULL
                      OR difficulty IS NULL OR chainwork IS NULL OR size IS NULL OR stripped_size IS NULL
                      OR weight IS NULL OR transaction_count IS NULL OR last_modified IS NULL
                      OR (previousblockhash IS NULL AND number != 0),
                      'a block with a NULL in a column that has none')
            + throwIf(date IS NULL OR date != extract(_path, 'date=([0-9]{4}-[0-9]{2}-[0-9]{2})/'),
                      'a file whose date column is not its directory''s date') AS chk
    FROM $(awsbc_s3 blocks "$files" Parquet "$AWSBC_BLOCKS_STRUCT"))
SQL
        ;;
        bitcoin_transactions) cat <<SQL
SELECT
    toUInt32(assumeNotNull(block_number) + chk) AS block_number,
    toUInt32(assumeNotNull(index)) AS transaction_index,
    assumeNotNull(txid) AS txid,
    assumeNotNull(hash) AS hash,
    assumeNotNull(block_hash) AS block_hash,
    toDateTime(assumeNotNull(block_timestamp), 'UTC') AS block_timestamp,
    toDate(assumeNotNull(date)) AS date,
    assumeNotNull(is_coinbase) AS is_coinbase,
    toUInt32(assumeNotNull(input_count)) AS input_count,
    toUInt32(assumeNotNull(output_count)) AS output_count,
    toUInt64(round(ifNull(input_value, 0) * 100000000)) AS input_value,
    toUInt64(round(assumeNotNull(output_value) * 100000000)) AS output_value,
    -- input_value and output_value here are the satoshi columns above, not the source's
    if(fee IS NULL AND NOT is_coinbase, toUInt64(input_value - output_value),
       toUInt64(round(ifNull(fee, 0) * 100000000))) AS fee,
    toUInt32(assumeNotNull(size)) AS size,
    toUInt32(assumeNotNull(virtual_size)) AS virtual_size,
    assumeNotNull(version) AS version,
    toUInt32(assumeNotNull(lock_time)) AS lock_time,
    toDateTime64(assumeNotNull(last_modified), 6, 'UTC') AS last_modified
FROM (
    SELECT * EXCEPT (inputs, outputs),
           throwIf(txid IS NULL OR hash IS NULL OR block_hash IS NULL OR block_number IS NULL
                   OR block_timestamp IS NULL OR index IS NULL OR is_coinbase IS NULL
                   OR input_count IS NULL OR output_count IS NULL OR output_value IS NULL
                   OR size IS NULL OR virtual_size IS NULL OR version IS NULL OR lock_time IS NULL
                   OR last_modified IS NULL,
                   'a transaction with a NULL in a column that has none')
         + throwIf((input_value IS NULL) != is_coinbase OR (fee IS NOT NULL AND is_coinbase),
                   'an input value missing from an ordinary transaction, or a fee or input value on a coinbase')
         + throwIf(fee IS NULL AND NOT is_coinbase AND round(input_value * 100000000) < round(output_value * 100000000),
                   'an ordinary transaction without a fee whose outputs exceed its inputs')
         + throwIf(date IS NULL OR date != extract(_path, 'date=([0-9]{4}-[0-9]{2}-[0-9]{2})/'),
                   'a file whose date column is not its directory''s date') AS chk
    FROM $(awsbc_s3 transactions "$files" Parquet "$AWSBC_TX_STRUCT"))
SQL
        ;;
        bitcoin_outputs) cat <<SQL
SELECT
    ifNull(o.address, '') AS address,
    toUInt32(assumeNotNull(block_number) + chk) AS block_number,
    assumeNotNull(txid) AS txid,
    toUInt32(assumeNotNull(o.index)) AS output_index,
    toUInt64(round(assumeNotNull(o.value) * 100000000)) AS value,
    ifNull(o.type, '') AS type,
    toUInt8(ifNull(o.required_signatures, 0)) AS required_signatures,
    assumeNotNull(is_coinbase) AS is_coinbase,
    toDateTime(assumeNotNull(block_timestamp), 'UTC') AS block_timestamp,
    toDate(assumeNotNull(date)) AS date,
    ifNull(o.script_hex, '') AS script_hex,
    ifNull(o.script_asm, '') AS script_asm,
    toDateTime64(assumeNotNull(last_modified), 6, 'UTC') AS last_modified
FROM (
    SELECT txid, block_number, block_timestamp, is_coinbase, date, last_modified, outputs,
           throwIf(txid IS NULL OR block_number IS NULL OR block_timestamp IS NULL
                   OR is_coinbase IS NULL OR last_modified IS NULL,
                   'a transaction with a NULL in a column that has none')
         + throwIf(arrayExists(o -> o.index IS NULL OR o.value IS NULL OR o.value < 0, outputs),
                   'an output without an index or a value')
         + throwIf(date IS NULL OR date != extract(_path, 'date=([0-9]{4}-[0-9]{2}-[0-9]{2})/'),
                   'a file whose date column is not its directory''s date') AS chk
    FROM $(awsbc_s3 transactions "$files" Parquet "$AWSBC_TX_STRUCT"))
ARRAY JOIN outputs AS o
SQL
        ;;
        bitcoin_inputs) cat <<SQL
SELECT
    ifNull(i.address, '') AS address,
    toUInt32(assumeNotNull(block_number) + chk) AS block_number,
    assumeNotNull(txid) AS txid,
    toUInt32(assumeNotNull(i.index)) AS input_index,
    assumeNotNull(i.spent_transaction_hash) AS spent_transaction_hash,
    toUInt32(assumeNotNull(i.spent_output_index)) AS spent_output_index,
    toUInt64(round(assumeNotNull(i.value) * 100000000)) AS value,
    ifNull(i.type, '') AS type,
    toUInt8(ifNull(i.required_signatures, 0)) AS required_signatures,
    toUInt32(assumeNotNull(i.sequence)) AS sequence,
    toDateTime(assumeNotNull(block_timestamp), 'UTC') AS block_timestamp,
    toDate(assumeNotNull(date)) AS date,
    ifNull(i.script_hex, '') AS script_hex,
    ifNull(i.script_asm, '') AS script_asm,
    arrayMap(w -> ifNull(w, ''), i.txinwitness) AS txinwitness,
    toDateTime64(assumeNotNull(last_modified), 6, 'UTC') AS last_modified
FROM (
    SELECT txid, block_number, block_timestamp, date, last_modified, inputs,
           throwIf(txid IS NULL OR block_number IS NULL OR block_timestamp IS NULL
                   OR last_modified IS NULL,
                   'a transaction with a NULL in a column that has none')
         + throwIf(arrayExists(i -> i.index IS NULL OR i.spent_transaction_hash IS NULL
                                    OR i.spent_output_index IS NULL OR i.value IS NULL
                                    OR i.value < 0 OR i.sequence IS NULL, inputs),
                   'an input without its index, the output it spends, its value or its sequence')
         + throwIf(date IS NULL OR date != extract(_path, 'date=([0-9]{4}-[0-9]{2}-[0-9]{2})/'),
                   'a file whose date column is not its directory''s date') AS chk
    FROM $(awsbc_s3 transactions "$files" Parquet "$AWSBC_TX_STRUCT"))
ARRAY JOIN inputs AS i
SQL
        ;;
        *) die "unknown table $t" ;;
    esac
}

# awsbc_expected_sql <table> <files> - per day, the number of rows the source says the table
# should get from those files: Parquet's own row count for blocks and transactions, the sum of
# the transactions' input_count / output_count for inputs and outputs. Measured independently of
# the SELECT above, so the two can disagree.
awsbc_expected_sql() {
    local t="$1" files="$2" src col
    src="$(awsbc_source "$t")"
    case "$t" in
        bitcoin_blocks|bitcoin_transactions) cat <<SQL
SELECT extract(_path, 'date=([0-9]{4}-[0-9]{2}-[0-9]{2})/') AS d, sum(num_rows)
FROM $(awsbc_s3 "$src" "$files" ParquetMetadata)
GROUP BY d ORDER BY d SETTINGS $AWSBC_READ_SETTINGS
SQL
        ;;
        bitcoin_inputs|bitcoin_outputs)
            col=output_count; [ "$t" = bitcoin_outputs ] || col=input_count
            cat <<SQL
SELECT extract(_path, 'date=([0-9]{4}-[0-9]{2}-[0-9]{2})/') AS d, sum(assumeNotNull($col))
FROM $(awsbc_s3 "$src" "$files" Parquet "$col Nullable(Int64)")
GROUP BY d ORDER BY d SETTINGS $AWSBC_READ_SETTINGS
SQL
        ;;
    esac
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
    ch_query "SELECT toString(date), count() FROM \`$DB\`.\`$s\` GROUP BY date ORDER BY date FORMAT TSV" > "$u/got.tsv"
    dups="$(( $(awk -F'\t' '{s += $2} END {print s + 0}' "$u/raw.tsv") - $(awk -F'\t' '{s += $2} END {print s + 0}' "$u/got.tsv") ))"
    [ "$dups" = 0 ] || warn "$t: the source repeats $dups rows within $(head -1 "$u/days.tsv" | cut -f1)..$(tail -1 "$u/days.tsv" | cut -f1); kept once"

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
