#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

T="\`$DB\`.merklemap_dns"
L="\`$DB\`.merklemap_loads"
: "${MERKLEMAP_CHUNK_LINES:=10000000}"

# MerkleMap's page: "more than 4 billion records" across ">700 million hostnames". A row here is one
# query, which holds several records, so the row count is lower than that; the hostname count is not.
assert_min_rows merklemap_dns 1000000000

# The load reached the end of the file: chunks 1..N with no gap, every one full but the last, which
# is the only way the ledger can tell a finished load from one that stopped at a chunk boundary.
assert_query "the ledger holds chunks 1..N with no gap, all full but the last, which is short" "
    SELECT count() = max(chunk) AND countIf(lines != $MERKLEMAP_CHUNK_LINES) = 1
       AND argMax(lines, chunk) < $MERKLEMAP_CHUNK_LINES
    FROM $L FINAL"
assert_query "over 700 million hostnames, as MerkleMap states" "SELECT sum(lines) > 700000000 FROM $L FINAL"

# Measured from the table, not from the ledger the loader wrote: a chunk moved twice, or a move that
# never finished, shows here and nowhere else.
assert_query "merklemap_dns holds exactly the results the ledger counted in the source" "
    SELECT (SELECT count() FROM $T) = (SELECT sum(results) FROM $L FINAL)"
assert_query "no chunk is left in a staging table" "
    SELECT count() = 0 FROM system.tables WHERE database = '$DB' AND name LIKE 'merklemap\\_dns\\_stage\\_%'"

assert_query "the scan is of 2024-10" "
    SELECT min(query_time) >= '2024-10-01' AND max(query_time) < '2024-12-01' FROM $T"
assert_query "every row has a record type" "SELECT countIf(type = '') = 0 FROM $T"
assert_query "answers have values or a CNAME far more often than not" "
    SELECT countIf(error = '' AND (notEmpty(values) OR notEmpty(cname))) > 0.9 * countIf(error = '') FROM $T"
assert_query "most hostnames have an A record" "
    SELECT countIf(type = 'A') > 0.5 * (SELECT sum(lines) FROM $L FINAL) FROM $T"
monitor_finish
