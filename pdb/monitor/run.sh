#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# ~250 k entries and ~1 M chains in 2026.
assert_min_rows pdb_entries 240000
assert_min_rows pdb_chains 800000
assert_unique pdb_entries pdb_id
assert_unique pdb_chains "pdb_id, chain"
assert_query "the newest entry is recent" "
    SELECT max(deposited) >= today() - 30 FROM \`$DB\`.pdb_entries"
# MM/DD/YY dates: the first PDB entries were deposited in the 1970s; none in the future.
assert_query "deposition dates are in the PDB's lifetime" "
    SELECT min(deposited) >= '1971-01-01' AND max(deposited) <= today() FROM \`$DB\`.pdb_entries"
assert_query "every entry has a type" "
    SELECT countIf(entry_type = '') = 0 FROM \`$DB\`.pdb_entries"
assert_query "every chain belongs to an entry" "
    SELECT countIf(pdb_id NOT IN (SELECT pdb_id FROM \`$DB\`.pdb_entries)) = 0 FROM \`$DB\`.pdb_chains"
assert_query "stated chain lengths match the sequences" "
    SELECT countIf(length != length(sequence)) = 0 FROM \`$DB\`.pdb_chains"
# 1TUP: p53 core domain bound to DNA (Cho et al., Science 1994), deposited 11 July 1995, 2.2 angstrom.
assert_query "1TUP is p53 bound to DNA" "
    SELECT count() = 1 AND any(deposited) = '1995-07-11' AND any(entry_type) = 'prot-nuc'
    FROM \`$DB\`.pdb_entries WHERE pdb_id = '1TUP'"
monitor_finish
