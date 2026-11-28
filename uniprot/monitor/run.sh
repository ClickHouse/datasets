#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# 2026_04: 154.2 M entries, 227/126/41 M UniRef clusters.
assert_min_rows uniprot_proteins 150000000
assert_min_rows uniprot_idmapping 150000000
assert_min_rows uniref_clusters 380000000

# Each table is replaced per release, so the newest ledger row describes it - and the ledger's
# source count is the release notes' own, checked by the loader before the swap.
for t in uniprot_proteins uniprot_idmapping uniref_clusters; do
    assert_query "$t: the newest release's row count matches the table" "
        SELECT (SELECT rows FROM \`$DB\`.uniprot_releases FINAL WHERE table_name = '$t' ORDER BY loaded_at DESC LIMIT 1)
             = (SELECT count() FROM \`$DB\`.$t)"
done
# Releases are eight weeks apart; twelve weeks catches a missed one.
assert_query "the loaded release is recent" "
    SELECT max(loaded_at) >= now() - INTERVAL 84 DAY FROM \`$DB\`.uniprot_releases FINAL WHERE table_name = 'uniprot_proteins'"
assert_query "all three tables are on the same release" "
    SELECT uniqExact(r) = 1 FROM (
        SELECT table_name, argMax(release, loaded_at) AS r FROM \`$DB\`.uniprot_releases FINAL GROUP BY table_name)"

assert_unique uniprot_proteins accession
assert_query "Swiss-Prot is about half a million entries" "
    SELECT countIf(reviewed) BETWEEN 500000 AND 700000 FROM \`$DB\`.uniprot_proteins"

# The flat file is parsed field by field in SQL; a field the parser stops finding fills with
# defaults in silence. Every entry has a name, an organism, a sequence and a creation date.
assert_query "every entry has a protein name" "
    SELECT countIf(protein_name = '') / count() < 0.001 FROM \`$DB\`.uniprot_proteins"
assert_query "every entry has a taxon" "
    SELECT countIf(tax_id = 0) = 0 FROM \`$DB\`.uniprot_proteins"
assert_query "every entry has a creation date" "
    SELECT countIf(created < '1986-01-01') = 0 FROM \`$DB\`.uniprot_proteins"
assert_query "stated lengths match the sequences" "
    SELECT countIf(length != length(sequence)) = 0 FROM \`$DB\`.uniprot_proteins"
assert_query "cross-references were parsed" "
    SELECT countIf(empty(cross_references)) / count() < 0.01 FROM \`$DB\`.uniprot_proteins WHERE reviewed"

# p53, the most cited protein there is.
assert_query "P04637 is human p53 with its 393 residues" "
    SELECT toUInt8(entry_name = 'P53_HUMAN' AND gene = 'TP53' AND tax_id = 9606 AND length = 393
       AND startsWith(sequence, 'MEEPQSDPSV') AND reviewed AND protein_existence = 1
       AND has(arrayMap(x -> x.database, cross_references), 'PDB') AND length(pubmed_ids) > 100)
    FROM \`$DB\`.uniprot_proteins WHERE accession = 'P04637'"
assert_query "p53's UniRef clusters are in uniref_clusters" "
    SELECT count() = 3 FROM \`$DB\`.uniref_clusters
    WHERE cluster_id IN (SELECT arrayJoin([uniref100, uniref90, uniref50]) FROM \`$DB\`.uniprot_idmapping WHERE accession = 'P04637')"
assert_query "UniRef cluster counts nest: 100 > 90 > 50" "
    SELECT countIf(identity = 100) > countIf(identity = 90) AND countIf(identity = 90) > countIf(identity = 50)
    FROM \`$DB\`.uniref_clusters"

monitor_finish
