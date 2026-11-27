#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# Every chromosome of every dataset is in the ledger, and the ledger - the record count the parser
# took from each file - adds up to the table. Twenty-four chromosomes each (1-22, X, Y).
for ds in genomes exomes joint; do
    assert_query "gnomad_$ds: all 24 chromosomes are loaded" "
        SELECT uniqExact(chrom) = 24 FROM \`$DB\`.gnomad_files FINAL WHERE dataset = '$ds'"
    assert_query "gnomad_$ds: the table holds exactly what the files had" "
        SELECT (SELECT sum(records) FROM \`$DB\`.gnomad_files FINAL WHERE dataset = '$ds')
             = (SELECT count() FROM \`$DB\`.gnomad_$ds)"
    assert_query "gnomad_$ds: every chromosome's rows match its file" "
        SELECT countIf(f.records != t.c) = 0
        FROM (SELECT chrom, records FROM \`$DB\`.gnomad_files FINAL WHERE dataset = '$ds') AS f
        LEFT JOIN (SELECT chrom, count() AS c FROM \`$DB\`.gnomad_$ds GROUP BY chrom) AS t USING (chrom)"
done

# gnomAD v4.1's own numbers: 759 M variants in the genomes, 183 M in the exomes (passing and not).
assert_min_rows gnomad_genomes 700000000
assert_min_rows gnomad_exomes 150000000

# INFO is parsed by name into typed columns; a field that stopped parsing fills with NULLs. Allele
# numbers exist for every site, frequencies for nearly all, VEP for almost every variant.
assert_query "allele counts were parsed (genomes, chr21)" "
    SELECT countIf(AN IS NULL) = 0 AND countIf(AF IS NULL) / count() < 0.01 AND countIf(empty(vep)) / count() < 0.01
    FROM \`$DB\`.gnomad_genomes WHERE chrom = 'chr21'"
assert_query "frequencies are AC / AN (genomes, chr21)" "
    SELECT countIf(AN > 0 AND abs(AF - AC / AN) > 1e-5) = 0 FROM \`$DB\`.gnomad_genomes WHERE chrom = 'chr21'"
# BRCA1 c.68_69del (185delAG), the Ashkenazi founder mutation: in gnomAD, and at its highest
# frequency in the Ashkenazi Jewish group.
assert_query "the BRCA1 185delAG founder mutation peaks in Ashkenazi Jews" "
    SELECT count() >= 1 AND any(AF_asj) > any(AF_nfe) * 5
    FROM \`$DB\`.gnomad_exomes WHERE chrom = 'chr17' AND pos = 43124027 AND ref = 'ACT' AND alt = 'A'"

monitor_finish
