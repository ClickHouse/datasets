#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# STRING v12.0: 12,535 organisms, 59.3 M proteins.
assert_query "all 12,535 organisms" "SELECT count() = 12535 FROM \`$DB\`.string_species"
assert_min_rows string_proteins 59000000
assert_min_rows string_sequences 59000000
assert_min_rows string_links 10000000000
assert_query "every table holds what its file had" "
    SELECT count() = 6 AND countIf(f.lines != t.c) = 0 FROM \`$DB\`.string_files AS f FINAL
    INNER JOIN (SELECT 'string_links' AS n, count() AS c FROM \`$DB\`.string_links
                UNION ALL SELECT 'string_physical_links', count() FROM \`$DB\`.string_physical_links
                UNION ALL SELECT 'string_aliases', count() FROM \`$DB\`.string_aliases
                UNION ALL SELECT 'string_proteins', count() FROM \`$DB\`.string_proteins
                UNION ALL SELECT 'string_sequences', count() FROM \`$DB\`.string_sequences
                UNION ALL SELECT 'string_species', count() FROM \`$DB\`.string_species) AS t ON t.n = f.table_name"
assert_query "every protein has a sequence of its stated length (human)" "
    SELECT countIf(p.size != length(s.sequence)) = 0
    FROM \`$DB\`.string_proteins AS p INNER JOIN \`$DB\`.string_sequences AS s USING (tax_id, protein_id)
    WHERE tax_id = 9606"
assert_query "links are symmetric (human, TP53)" "
    SELECT (SELECT count() FROM \`$DB\`.string_links WHERE tax_id = 9606 AND protein1 = '9606.ENSP00000269305')
         = (SELECT count() FROM \`$DB\`.string_links WHERE tax_id = 9606 AND protein2 = '9606.ENSP00000269305')"
assert_query "TP53 and MDM2 are linked with the highest confidence" "
    SELECT max(combined_score) >= 900 FROM \`$DB\`.string_links
    WHERE tax_id = 9606 AND protein1 = '9606.ENSP00000269305' AND protein2 = '9606.ENSP00000258149'"
monitor_finish
