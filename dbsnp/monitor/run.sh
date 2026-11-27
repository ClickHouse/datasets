#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# Build 157: about 1.2 billion RS records on each assembly.
assert_min_rows dbsnp_variants 2000000000
for asm in GRCh38 GRCh37; do
    assert_query "$asm: the table holds exactly the newest build's records" "
        SELECT (SELECT argMax(records, loaded_at) FROM \`$DB\`.dbsnp_files FINAL WHERE assembly = '$asm')
             = (SELECT count() FROM \`$DB\`.dbsnp_variants WHERE assembly = '$asm')"
done
assert_query "rs numbers were parsed" "
    SELECT countIf(rs = 0) = 0 FROM \`$DB\`.dbsnp_variants WHERE assembly = 'GRCh38' AND chrom = '22'"
assert_query "chromosomes were mapped from RefSeq accessions" "
    SELECT uniqExact(chrom) = 26 FROM \`$DB\`.dbsnp_variants WHERE assembly = 'GRCh38'"
# rs7412 is the APOE e2 allele: chr19:44908822 C>T on GRCh38, in APOE (gene 348), clinically annotated.
assert_query "rs7412 is APOE e2 at chr19:44908822" "
    SELECT count() = 1 AND any(pos) = 44908822 AND any(ref) = 'C' AND has(any(alts), 'T')
       AND has(arrayMap(g -> g.symbol, any(genes)), 'APOE') AND notEmpty(any(clinical_significance))
    FROM \`$DB\`.dbsnp_variants WHERE assembly = 'GRCh38' AND chrom = '19' AND rs = 7412"
assert_query "frequencies are fractions" "
    SELECT countIf(arrayExists(x -> x < 0 OR x > 1, arrayFilter(x -> x IS NOT NULL, arrayFlatten(mapValues(freq))))) = 0
    FROM \`$DB\`.dbsnp_variants WHERE assembly = 'GRCh38' AND chrom = '21'"
monitor_finish
