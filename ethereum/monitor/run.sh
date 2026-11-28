#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

D="\`$DB\`.ethereum_days"
B="\`$DB\`.ethereum_blocks"

# Measured from the source's own footers on 2026-11-28 (everything to 2026-11-27): 26,509,993
# blocks, 3,875,528,344 transactions, 7,974,342,545 logs, 4,231,444,561 token transfers,
# 19,485,169,348 traces and 110,133,688 contracts. The chain only grows.
assert_min_rows ethereum_blocks 26500000
assert_min_rows ethereum_transactions 3875000000
assert_min_rows ethereum_logs 7974000000
assert_min_rows ethereum_token_transfers 4231000000
assert_min_rows ethereum_traces 19485000000
assert_min_rows ethereum_contracts 110000000

# Against the source's own listing, not ours: every complete day the archive holds, older than two
# days, must be in the ledger with the file list it has now. Days the source does not have - 36
# early days of token_transfers, and 2020-11-01 of token_transfers, which AWS never wrote - are
# not listed, so they are not asked for; that gap is the source's and is in the README.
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

# The chain. The source starts at block 1 - the genesis block is not in it - and every height
# after it must be there exactly once.
assert_query "blocks run from 1 to the tip without a gap" "
    SELECT min(number) = 1 AND max(number) = count() FROM $B FINAL"
assert_query "each block's parent is the block before it, over the last 30 days" "
    SELECT countIf(b.parent_hash != p.parent) = 0 AND count() = 220000 FROM $B AS b FINAL
    INNER JOIN (SELECT number + 1 AS number, hash AS parent FROM $B FINAL
                WHERE number >= (SELECT max(number) - 220000 FROM $B)) AS p USING (number)
    WHERE b.number > (SELECT max(number) - 220000 FROM $B)"
# A block says how many transactions it has, from the block file; the transactions loaded, as
# the ledger counted them from the transaction files, must be exactly that many. Measured on
# the source for every day to 2026-11-27: they agree on all 4,131 days.
assert_query "the blocks' transaction counts sum to the transactions loaded" "
    SELECT (SELECT sum(transaction_count) FROM $B FINAL
            WHERE date <= (SELECT max(date) FROM $D WHERE \`table\` = 'ethereum_transactions'))
         = (SELECT sum(r) FROM (SELECT argMax(rows, loaded_at) AS r FROM $D
                                WHERE \`table\` = 'ethereum_transactions' GROUP BY date))"
# London and the Merge, where the source's columns change meaning.
assert_query "base fee appears at London (block 12,965,000) and not before" "
    SELECT countIf(number < 12965000 AND base_fee_per_gas IS NOT NULL) = 0
       AND countIf(number >= 12965000 AND base_fee_per_gas IS NULL) = 0 FROM $B"
assert_query "difficulty is zero after the Merge (block 15,537,394) and not before" "
    SELECT countIf(number < 15537394 AND difficulty = 0) = 0
       AND countIf(number >= 15537394 AND difficulty != 0) = 0 FROM $B"

# The 'None' strings of the source must not survive the load: an address is 0x and 40 hex digits
# or, where the column allows it, empty. Checked on a slice of each table's sort key - a sender
# prefix, one busy callee - so the cost stays small.
assert_query "transaction addresses are well-formed, in the senders starting 0x00" "
    SELECT countIf(NOT match(from_address, '^0x[0-9a-f]{40}\$') OR NOT match(to_address, '^(0x[0-9a-f]{40})?\$')) = 0
    FROM \`$DB\`.ethereum_transactions WHERE from_address LIKE '0x00%'"
assert_query "no trace keeps the source's literal None" "
    SELECT countIf(error = 'None' OR trace_address = 'None' OR call_type = 'None' OR transaction_hash = 'None') = 0
    FROM \`$DB\`.ethereum_traces WHERE to_address = '0xdac17f958d2ee523a2206206994597c13d831ec7'"

monitor_finish
