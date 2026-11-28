#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

D="\`$DB\`.bitcoin_days"

# Measured from the source's own footers on 2026-11-28 (everything to 2026-11-27): 977,866
# blocks, 1,487,881,126 transactions, 3,579,597,241 inputs and 4,036,080,274 outputs. The chain
# only grows.
assert_min_rows bitcoin_blocks 977000
assert_min_rows bitcoin_transactions 1487000000
assert_min_rows bitcoin_inputs 3579000000
assert_min_rows bitcoin_outputs 4036000000

# Against the source's own listing, not ours: every complete day the archive holds, older than two
# days, must be in the ledger with the file list it has now. A row count or a date range is
# satisfied by a fraction of the data; this is not. Two days of slack, because a day can be
# listed and still be loading.
listing="$WORK_DIR/listing.tsv" ledger="$WORK_DIR/ledger.tsv"
if ( awsbc_list "$listing" ) && awsbc_ledger "$ledger"; then
    missing="$(awsbc_pending "$listing" "$ledger" 2)" || missing="(the comparison failed)"
    if [ -z "$missing" ]; then
        monitor_ok "every complete day of the source is loaded with its current files"
    else
        monitor_fail "$(grep -c . <<<"$missing") (table, day) pairs of the source are not loaded or have changed since, e.g. $(head -3 <<<"$missing" | cut -f1,2 | tr '\t\n' ' ,')"
    fi
else
    monitor_fail "could not list the source or read the ledger"
fi

# The ledger against the tables. Each table is a ReplacingMergeTree and a rewritten day is loaded
# again, so until the merge the table holds both loads: its count lies between the newest load of
# every day and every load ever recorded. Below the first is rows missing; above the second is
# rows nobody recorded - a load counted twice.
for t in $AWSBC_ALL_TABLES; do
    assert_query "$t: the row count is what the ledger recorded" "
        WITH (SELECT count() FROM \`$DB\`.$t) AS n
        SELECT n >= sum(latest) AND n <= sum(total) FROM (
            SELECT argMax(rows, loaded_at) AS latest, sum(rows) AS total
            FROM $D WHERE \`table\` = '$t' GROUP BY date)"
    assert_query "$t: the newest day is at most three days old" "
        SELECT max(date) >= today() - 3 FROM $D WHERE \`table\` = '$t'"
done
# The four tables are loaded separately; they must cover the same days.
assert_query "all four tables cover the same days" "
    SELECT count() = 4 AND uniqExact(days) = 1 FROM (
        SELECT \`table\`, arraySort(groupUniqArray(date)) AS days FROM $D GROUP BY \`table\`)"

# The chain itself. Heights 0 to the tip, each exactly once.
assert_query "blocks run from the genesis block to the tip without a gap" "
    SELECT min(number) = 0 AND max(number) + 1 = count() FROM \`$DB\`.bitcoin_blocks FINAL"
assert_query "the genesis block is the one everybody knows" "
    SELECT hash = '000000000019d6689c085ae165831e934ff763ae46a2a6c172b3f1b60a8ce26f'
    FROM \`$DB\`.bitcoin_blocks FINAL WHERE number = 0"
assert_query "each block's parent is the block before it" "
    SELECT countIf(b.previousblockhash != p.parent) = 0 AND count() + 1 = (SELECT count() FROM \`$DB\`.bitcoin_blocks FINAL)
    FROM \`$DB\`.bitcoin_blocks AS b FINAL
    INNER JOIN (SELECT number + 1 AS number, hash AS parent FROM \`$DB\`.bitcoin_blocks FINAL) AS p USING (number)"
# A block says how many transactions it has; the transactions table, as the ledger counted it,
# must hold exactly that many. Independent sources within the export: the block header file and
# the transaction file.
assert_query "the blocks' transaction counts sum to the transactions loaded" "
    SELECT (SELECT sum(transaction_count) FROM \`$DB\`.bitcoin_blocks FINAL WHERE date <= (SELECT max(date) FROM $D WHERE \`table\` = 'bitcoin_transactions'))
         = (SELECT sum(r) FROM (SELECT argMax(rows, loaded_at) AS r FROM $D WHERE \`table\` = 'bitcoin_transactions' GROUP BY date))"

# Money. Satoshis rounded from the source's floats must still add up: a transaction's fee is
# what went in minus what came out, checked over the last thirty days of the table (sorted by
# block, so this reads a sliver).
assert_query "fee = input value - output value, over the last 30 days" "
    SELECT countIf(NOT is_coinbase AND input_value - output_value != fee) = 0
    FROM \`$DB\`.bitcoin_transactions
    WHERE block_number >= (SELECT max(number) - 30 * 144 FROM \`$DB\`.bitcoin_blocks)"
# What is unspent - every output ever made minus every input ever spent - is the coin supply less
# what was never spendable, about 19.9 million BTC in late 2026 and never more than 21 million.
# The outputs of the genesis block and of the two BIP 30 duplicate coinbases are counted though
# unspendable, so this is a range, not an equality.
assert_query "the unspent total is between 19 and 21 million BTC" "
    SELECT ((SELECT sum(value) FROM \`$DB\`.bitcoin_outputs) - (SELECT sum(value) FROM \`$DB\`.bitcoin_inputs)) / 1e8
           BETWEEN 19000000 AND 21000000"

monitor_finish
