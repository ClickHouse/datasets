#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows reactome_pathways 20000
assert_min_rows reactome_hierarchy 20000
assert_min_rows reactome_mappings 5000000
assert_unique reactome_pathways pathway_id
assert_query "all five sources and three levels are present" "
    SELECT uniqExact(source) = 5 AND uniqExact(level) = 3 FROM \`$DB\`.reactome_mappings"
assert_query "hierarchy edges join pathways" "
    SELECT countIf(child NOT IN (SELECT pathway_id FROM \`$DB\`.reactome_pathways)) / count() < 0.01 FROM \`$DB\`.reactome_hierarchy"
assert_query "evidence is TAS or IEA" "
    SELECT countIf(evidence NOT IN ('TAS', 'IEA')) = 0 FROM \`$DB\`.reactome_mappings"
assert_query "human apoptosis contains TP53" "
    SELECT count() > 0 FROM \`$DB\`.reactome_mappings
    WHERE source = 'UniProt' AND level = 'all_levels' AND identifier = 'P04637' AND target_id = 'R-HSA-109581'"
monitor_finish
