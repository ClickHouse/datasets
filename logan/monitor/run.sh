#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# v1.2 is 38,124,741 runs; a newer version will only be larger.
assert_min_rows logan_assemblies 38000000
assert_query "the newest version's run count matches the table" "
    SELECT (SELECT runs FROM \`$DB\`.logan_versions FINAL ORDER BY loaded_at DESC LIMIT 1)
         = (SELECT count() FROM \`$DB\`.logan_assemblies)"
assert_unique logan_assemblies accession
assert_query "accessions are SRA runs" "
    SELECT countIf(NOT match(accession, '^(SRR|ERR|DRR)[0-9]+\$')) = 0 FROM \`$DB\`.logan_assemblies"
# Contigs are unitigs joined across the assembly graph, so there are almost never more contigs than
# unitigs - but not never: 6 runs of v1.2 have more (ERR5145940: 2,389 contigs, 102 unitigs), as
# published. A misaligned column would break this for millions. Nor is contig N50 always longer:
# 3.4 M runs have it shorter. The counts are NULL where Logan did not record them - 701 k runs for
# contigs, some for unitigs whose total length is still known - and were once loaded as 0.
assert_query "contigs outnumber unitigs only in a handful of runs" "
    SELECT countIf(contigs > unitigs) < 100 FROM \`$DB\`.logan_assemblies WHERE contigs IS NOT NULL AND unitigs IS NOT NULL"
assert_query "most runs assembled" "
    SELECT countIf(contigs > 0) / count() > 0.9 FROM \`$DB\`.logan_assemblies"
assert_query "processing dates are in Logan's lifetime" "
    SELECT min(processed_at) >= '2023-01-01' AND max(processed_at) <= now() FROM \`$DB\`.logan_assemblies"
monitor_finish
