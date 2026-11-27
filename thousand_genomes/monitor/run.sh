#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_query "all 3,202 samples, each with a population" "
    SELECT count() = 3202 AND countIf(population = '') = 0 FROM \`$DB\`.thousand_genomes_samples"
assert_query "23 chromosomes loaded" "SELECT count() = 23 FROM \`$DB\`.thousand_genomes_files FINAL"
assert_query "the table holds exactly the files' records" "
    SELECT (SELECT sum(records) FROM \`$DB\`.thousand_genomes_files FINAL) = (SELECT count() FROM \`$DB\`.thousand_genomes_variants)"
# The genotype arrays must agree with the INFO counts: AC alleles on the two haplotypes, and
# AN = 2 x (samples - missing) on autosomes.
assert_query "genotypes reproduce the allele counts (chr21)" "
    SELECT countIf(AC != length(hap1_alt) + length(hap2_alt)) = 0 AND countIf(AN != 2 * (3202 - length(missing))) = 0
    FROM \`$DB\`.thousand_genomes_variants WHERE chrom = 'chr21'"
assert_query "sample indexes are in range" "
    SELECT countIf(arrayExists(x -> x >= 3202, hap1_alt) OR arrayExists(x -> x >= 3202, hap2_alt)) = 0
    FROM \`$DB\`.thousand_genomes_variants WHERE chrom = 'chr22'"
assert_min_rows thousand_genomes_variants 60000000
monitor_finish
