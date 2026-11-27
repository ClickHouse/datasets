# 1000 Genomes — 3,202 human genomes at 30x, every genotype

The 1000 Genomes Project sequenced people from 26 populations across five continents; the New York
Genome Center later resequenced all of them to 30x coverage, added 698 relatives (602
parent-child trios), and produced a phased panel of SNVs, indels and structural variants
(Byrska-Bishop et al., Cell 2022). It is the reference panel for human genetic diversity — used
for imputation, for population-genetics teaching, and as the background against which a variant
is judged common or rare in a population.

## Tables

| Table | Rows | Description |
|---|---|---|
| `thousand_genomes_variants` | ~73 M | one row per variant: every INFO field (allele counts and frequencies per superpopulation, structural-variant fields) and the genotypes |
| `thousand_genomes_samples` | 3,202 | the samples: population, superpopulation, sex, family and parents |
| `thousand_genomes_files` | 23 | the ledger of chromosome VCFs loaded |

The genotypes are stored sparsely, because most samples carry the reference at most sites:
`hap1_alt` and `hap2_alt` list the indexes of the samples whose first and second haplotype carry
the alternate allele, and `missing` those with no call. A sample index is
`thousand_genomes_samples.sample_index`. So `has(hap1_alt, i) OR has(hap2_alt, i)` asks whether
sample *i* carries the variant, `has(hap1_alt, i) AND has(hap2_alt, i)` whether it is homozygous,
and `ARRAY JOIN arrayConcat(hap1_alt, hap2_alt)` turns a variant into its carriers. GRCh38,
sorted by position.

## Where it comes from

The phased panel at
[ftp.1000genomes.ebi.ac.uk/.../20220422_3202_phased_SNV_INDEL_SV](https://ftp.1000genomes.ebi.ac.uk/vol1/ftp/data_collections/1000G_2504_high_coverage/working/20220422_3202_phased_SNV_INDEL_SV/),
parsed by `lib/bio/vcf2tsv` in its genotype mode; every chromosome is checked against its record
count, and the monitor checks that the genotype arrays reproduce the INFO allele counts.

## Licence

No restriction on use. The data reuse statement asks for an acknowledgement of the Coriell cell
lines and a citation of Byrska-Bishop et al., *High-coverage whole-genome sequencing of the
expanded 1000 Genomes Project cohort including 602 trios*, Cell 2022.

## Updates

None: a frozen release.
