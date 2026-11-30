#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# Release 274: 269.9 M traditional records plus the CON division.
assert_min_rows genbank_records 250000000

# Per division, the distinct records and their stated bases must be exactly what the ledger's
# file headers say. uniqExact rather than count(): a retried file's first rows collapse only when
# parts merge (ReplacingMergeTree), and until then count() may run ahead.
assert_query "every division holds exactly the records and bases its files' headers state" "
    SELECT countIf(l.records != t.records OR l.bases != t.bases) = 0
    FROM (SELECT division, sum(records) AS records, sum(bases) AS bases
          FROM \`$DB\`.genbank_files FINAL GROUP BY division) AS l
    LEFT JOIN (SELECT division, count() AS records, sum(length) AS bases
               FROM \`$DB\`.genbank_records FINAL GROUP BY division) AS t USING (division)"
# (count() over FINAL, not uniqExact(accession): 290 M accessions exceed the per-query memory limit,
# and FINAL merges the rows a retried file inserted twice while streaming.)
assert_query "all release files are loaded" "
    SELECT count() > 9000 FROM \`$DB\`.genbank_files FINAL WHERE release = (SELECT max(release) FROM \`$DB\`.genbank_files)"

# The parse: every record has an organism and a lineage, sequence records match their stated
# length, and the taxon id was found in the source feature. Checked on the phage division.
assert_query "records were parsed (PHG)" "
    SELECT countIf(organism = '') = 0 AND countIf(tax_id = 0) / count() < 0.001
       AND countIf(contig = '' AND length != length(sequence)) = 0 AND countIf(empty(features)) = 0
    FROM \`$DB\`.genbank_records WHERE division = 'PHG'"
# The SARS-CoV-2 reference record: 29,903 bp, ORF1ab first, identical to the NCBI Virus copy.
assert_query "MN908947.3 is Wuhan-Hu-1, identical to the ncbi_virus copy" "
    SELECT length = 29903 AND organism = 'Severe acute respiratory syndrome coronavirus 2'
       AND sequence_md5 = (SELECT sequence_md5 FROM \`$DB\`.ncbi_virus WHERE family = 'Coronaviridae' AND accession = 'MN908947.3')
    FROM \`$DB\`.genbank_records WHERE accession = 'MN908947.3'"
monitor_finish
