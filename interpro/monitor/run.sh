#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows interpro_entries 40000
assert_min_rows interpro_matches 1000000000
assert_query "the matches are exactly the manifest's rows" "
    SELECT (SELECT sum(rows) FROM \`$DB\`.interpro_files FINAL) = (SELECT count() FROM \`$DB\`.interpro_matches)"
assert_query "every file of the release is loaded" "
    SELECT count() >= 58 FROM \`$DB\`.interpro_files FINAL"
assert_unique interpro_entries accession
assert_query "integrated matches name an InterPro entry that exists" "
    SELECT countIf(interpro_accession NOT IN (SELECT accession FROM \`$DB\`.interpro_entries)) = 0
    FROM \`$DB\`.interpro_matches WHERE match_database = 'PFAM' AND interpro_accession != ''"
assert_query "match locations lie within the protein" "
    SELECT countIf(location_end > protein_length OR location_start > location_end) = 0 FROM \`$DB\`.interpro_matches WHERE match_database = 'PFAM'"
assert_query "p53 has its P53 DNA-binding domain (PF00870)" "
    SELECT count() >= 1 FROM \`$DB\`.interpro_matches WHERE match_database = 'PFAM' AND match_accession = 'PF00870' AND protein_accession = 'P04637'"
monitor_finish
