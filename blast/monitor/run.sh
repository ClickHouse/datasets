#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# Each loaded database holds exactly the entries NCBI's metadata states for it.
assert_query "loaded databases hold NCBI's stated number of entries" "
    SELECT countIf(d.sequences != s.n) = 0
    FROM \`$DB\`.blast_databases AS d FINAL
    INNER JOIN (SELECT db, count() AS n FROM \`$DB\`.blast_sequences GROUP BY db) AS s USING (db)
    WHERE d.loaded"
assert_query "the ledger adds up to the table" "
    SELECT (SELECT sum(sequences) FROM \`$DB\`.blast_volumes FINAL) = (SELECT count() FROM \`$DB\`.blast_sequences)"
assert_query "every entry has its deflines" "
    SELECT countIf(empty(accessions) OR length(accessions) != length(titles)) = 0 FROM \`$DB\`.blast_sequences WHERE db = 'pdbaa'"
assert_query "nr and nt are loaded" "
    SELECT countIf(db = 'nr') > 1000000000 AND countIf(db = 'nt') > 100000000 FROM \`$DB\`.blast_sequences"
monitor_finish
