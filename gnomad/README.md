# gnomAD — human genetic variation in 807,000 people

The Genome Aggregation Database is the reference for how common a human genetic variant is. Version
4 aggregates 730,947 exomes and 76,215 whole genomes from large-scale sequencing projects, and for
every variant site it reports allele counts and frequencies overall and per genetic ancestry group
and sex, the filtering-allele frequency used to rule variants out as causes of rare disease,
quality metrics, in-silico predictions (CADD, REVEL, PolyPhen, SIFT, phyloP, Pangolin) and the
predicted consequence on every overlapping transcript (VEP).

## Tables

| Table | Rows | Description |
|---|---|---|
| `gnomad_genomes` | ~760 M | variant sites in the 76 k genomes (v4.1.1), 241 INFO fields |
| `gnomad_exomes` | ~183 M | variant sites in the 731 k exomes (v4.1.1), 414 INFO fields, incl. non-UK Biobank subsets |
| `gnomad_joint` | ~900 M | both combined, with joint, exome and genome frequencies side by side (v4.1), 664 fields |
| `gnomad_files` | 72 | the ledger: each chromosome file loaded, with the record count the parser took from it |

Every INFO field of the VCFs is a typed column, named exactly as gnomAD names it, so the
[gnomAD documentation](https://gnomad.broadinstitute.org/help) applies directly: `AC_afr_XX` is
the allele count in African/African-American XX individuals. `vep` is an array of named tuples, one
per transcript (`allele`, `consequence`, `impact`, `symbol`, `gene`, `feature`, `biotype`,
`hgvsc`, `hgvsp`, `canonical`, `mane_select`, `lof`, ... — 46 fields). The schemas are generated
from the VCF headers by `gen-schema.py`.

One row per (chrom, pos, ref, alt), GRCh38, 1-based, sorted by position: a region query is a
narrow range. `filters` is empty for a passing variant.

## Where it comes from

The public VCFs in `s3://gnomad-public-us-east-1` (AWS Open Data), one per chromosome, streamed
through `lib/bio/vcf2tsv` — which splits INFO into one column per field with a hash table, where
a by-name lookup in SQL would cost hundreds of string comparisons per field per row — and cast in
SQL. Each chromosome is loaded into its own staging table and moved in only when the parser's
record count matches the rows staged.

**Not loaded:** `spliceai_ds_max`, because gnomAD licenses SpliceAI scores CC BY-NC 4.0; the
coverage and allele-number-at-all-sites tables, the structural-variant and copy-number releases,
the gene constraint metrics, and the Hail tables (the same data in Hail's format).

## License

CC0: *"The primary data from the gnomAD exomes and genomes are available free of restrictions
under the Creative Commons Zero Public Domain Dedication."* Users of gnomAD agree not to attempt
to re-identify participants; these are aggregate site counts with no individual data. Cite Chen
et al., *A genomic mutational constraint map using variation in 76,156 human genomes*, Nature
2024, and the gnomAD v4 release.

## Updates

None scheduled: gnomAD releases are years apart. A new release regenerates the schemas with
`gen-schema.py` and loads into the same tables.
