# Genomics, sequence, protein and pathogen datasets we don't have yet

A survey, probed 2026-11-26/27 from this machine: sizes come from HEAD requests, FTP/S3/GCS
listings and parquet footers (`count()` via `clickhouse-local` with `NOSIGN`), licenses are quoted
from the source's own page. **Nothing below has been downloaded or parsed**, so a row count marked
*(est.)* is an estimate and one marked *(stated)* comes from the source's release notes. It extends
the 2026-11-11 pass that covered PubChem (since loaded), UniProt, ClinVar, dbSNP, PDB, AlphaFold,
STRING, ChEMBL, GO and InterPro; those findings are summarised at the end.

What the collection already holds nearby: `pubchem` (865 M compounds, 274 M bioactivities),
`pubmed` (45 M citations, 506 M references), `ncbi_genomes` (4.8 M assemblies - the catalogue, not
the sequences), `covid19` (Google's epidemiology table), and biodiversity observations (`gbif`,
`inaturalist`, `birds`, `movebank`, mostly unloaded). There is **no sequence data, no human
variation, no protein, no expression and no pathogen surveillance** at all.

Licenses: NCBI's policy covers everything from NCBI below - *"NCBI itself places no restrictions on
the use or distribution of the data contained therein"*, with the caveat that submitters may claim
IP (this matters mainly for GenBank's patent division). Since 2026-11-27 an NC license is not a
reason to skip: such data is catalogued and redistributed under its own terms, with the license
shipped in the dataset directory (as for OONI).

## Tier 1 - recommended, a direct load

| Dataset | Source | Size | Rows | License |
|---|---|---|---|---|
| **NCBI Virus** sequence metadata | `ftp.ncbi.nlm.nih.gov/genomes/Viruses/AllNuclMetadata/AllNuclMetadata.csv.zst` | 203 MB | 15.2 M (Datasets API count for taxon 10239) | NCBI |
| ... and the sequences | `genomes/Viruses/AllNucleotide/AllNucleotide.fa.zst`, header = bare accession | 6.2 GiB (279 GiB raw) | 15.2 M | NCBI |
| **SRA run metadata** | `s3://sra-pub-metadata-us-east-1/sra/metadata/` - 30 parquet files, rewritten daily | 14.1 GB | **45,566,977** (counted) | NCBI / NIH GDS |
| **Logan** assembly stats for all of SRA | `s3://logan-pub/stats/logan-seqstats-contigs-v1.2.parquet` | 2.0 GB | **38,124,741** (counted) | AWS registry: NCBI policy (repo has no license file) |
| **gnomAD v4.1** sites | `s3://gnomad-public-us-east-1/release/4.1.1/vcf/{exomes,genomes}/` + constraint, SV, CNV | 186 + 527 GiB VCF | ~183 M exome + ~760-850 M genome variants (est.) | CC0 |
| **AlphaFold DB v6** metadata | `ftp.ebi.ac.uk/pub/databases/alphafold/release/metadata/gdm_2025_09.csv` (+ `atbc_2026_02.csv` etc.) | 95 GB CSV | 241,070,489 (stated) | CC BY 4.0 |
| **ESM Metagenomic Atlas** metadata | `dl.fbaipublicfiles.com/esmatlas/v2023_02/metadata-rc2.parquet` | 16.9 GB | 773,846,840 (stated) | CC BY 4.0, "academic and commercial use" |
| **RNAcentral** release 28 | `ftp.ebi.ac.uk/pub/databases/RNAcentral/current_release/` - `id_mapping.tsv.gz`, `rnacentral_active.fasta.gz` | 2.7 + 11 GB | 61.0 M sequences, 283.7 M cross-refs (stated) | CC0 |
| **NCBI Pathogen Detection** | `ftp.ncbi.nlm.nih.gov/pathogen/Results/<org>/latest_snps/AMR/*.amr.metadata.tsv`, 109 organism groups, daily | 2.59 GB | ~3.0 M isolates (BigQuery `isolates`) | NCBI |
| **ENCODE** file/experiment catalogue | `encodeproject.org/search/?type=File&format=json` (plain curl UA; a Mozilla UA gets a WAF captcha) | small | 1,474,057 files, 27,043 experiments | "freely download, analyze and publish ... without restrictions" |
| **Human Protein Atlas** | `proteinatlas.org/download/tsv/*.tsv.zip` | ~0.5 GB | ~20 k genes; long tissue/cell tables in the millions | CC BY 4.0 |
| **Open Targets Platform 26.09** | `ftp.ebi.ac.uk/pub/databases/opentargets/platform/26.09/output/`, 61 parquet datasets | 43 GiB | not counted | CC0 - but drop `evidence_cancer_gene_census` (commercial terms) and review Europe PMC-derived tables |

Notes:

- **NCBI Virus** is the closest thing to "viruses" in one file: 23 columns (accession, SRA
  accession, species/genus/family, length, completeness, genotype, segment, geo location, host,
  isolation source, collection date, BioSample, title). SARS-CoV-2 is 9.23 M of the rows, influenza A
  1.71 M. Refreshed daily. The FASTA joins on accession; RefSeq viral (19,641 curated genomes,
  435 MB gbff) is a small optional third table.
- **Nextstrain** `data.nextstrain.org/files/ncov/open/metadata.tsv.zst` (954 MB) and
  `nextclade.tsv.zst` (2.42 GB) are the curated, Pango-lineage-annotated view of the same
  SARS-CoV-2 GenBank records, refreshed daily; small per-pathogen metadata exists for mpox, H3N2,
  H5N1, dengue, measles and zika. No license is stated on the files; the open set is GenBank + RKI
  (GISAID data is withheld). Good as a companion to NCBI Virus, not instead of it.
- **SRA** is the metadata layer over ~87 petabases of reads: one row per run with organism, assay,
  platform, library fields, sizes, country and a BioSample `attributes` array. `s3()` reads it
  directly; daily rewrite fits the cron. `SRA_Accessions.tab` (33 GB, daily) adds every
  study/sample/experiment with status and dates. Logan's stats parquet joins on the run accession
  and gives per-run assembly N50 and contig counts - the contigs themselves are petabyte scale.
- **gnomAD** has 240 INFO fields per variant (per-ancestry AC/AN/AF/nhomalt, CADD, REVEL, phyloP,
  a ~4.5 KB VEP string). **`spliceai_ds_max` must be dropped** - SpliceAI annotations are
  CC BY-NC 4.0 - or shipped under the NC terms. Load order: constraint (91 MiB), SV, CNV, exomes,
  then genomes; 4.1.1 re-issued the VCFs.
- **AlphaFold** from the EBI CSV, not the GCS bucket or BigQuery table (both frozen at v4,
  214.7 M). The Foldseek clusters (`s3://steineggerlab/afdb-cluster/`, CC BY 4.0, ~9 GiB) are a
  natural second table.
- **ESM Atlas** is frozen (no cron) and joins to MGnify on the MGYP id. Structures (15 TB) and
  embeddings are out of scope.

## Tier 2 - worth adding, needs a schema decision or a large load

| Dataset | Source | Size | Rows | License / catch |
|---|---|---|---|---|
| **1000 Genomes 30x** phased panel | EBI FTP `1000G_2504_high_coverage/.../20220422_3202_phased_SNV_INDEL_SV/` (the `s3://1000genomes` copies are **0-byte placeholders**) | 33 GB | ~73 M variants x 3,202 samples = 234 B genotypes | "available without embargo"; no formal license file |
| **MGnify** proteins 2026_07 | `ftp.ebi.ac.uk/pub/databases/metagenomics/peptide_database/current_release/` parquet | ~2 TB total; clusters 11 GB, biomes 24 GB, counts 22 GB | 5.74 B proteins (stated) | CC0 |
| **UniRef 50/90/100**, UniParc, idmapping | `ftp.uniprot.org/pub/databases/uniprot/uniref/`, `.../uniparc/` | 9 + 33 + 63 GB; UniParc 244 GiB FASTA / 700 GiB XML; idmapping 6.3 GB | 41 M / 126 M / 227 M clusters; UniParc 1.26 B | CC BY 4.0 |
| **CELLxGENE Census** cell metadata | `s3://cellxgene-census-public-us-west-2/cell-census/2025-11-08/` | obs 4.3 + 1.2 GB | ~218 M cells (162 M human) | CC BY; TileDB-SOMA, needs `tiledbsoma` to read - no parquet |
| **Pan-UK Biobank** GWAS | `s3://pan-ukb-us-east-1/sumstats_flat_files/`, 7,223 files | 6.73 TiB | ~170-200 B (phenotype x variant, est.) | CC BY 4.0 + UK Biobank terms, no re-identification |
| **ENCODE** peaks | `s3://encode-public/`, GRCh38 IDR thresholded peaks (12,053 files), narrowPeak (47,458), cCREs | 9 TiB of BED in total, the useful subset much smaller | billions (not measured) | unrestricted |
| **GenBank** release 274 | `ftp.ncbi.nlm.nih.gov/genbank/`, 9,613 `*.seq.gz` | 3.74 TiB | 270 M records, 9.38 Tbases (+6.74 B WGS/TSA records separately) | NCBI; patent division has IP caveat; flat files need a parser |
| **RefSeq** release 238 | `refseq/release/complete/` | protein 101 GiB + RNA 49 GiB (genomic 1.84 TiB) | 514.5 M proteins, 88.3 M RNA, 64.9 M genomic | NCBI |
| **Ensembl 116 / GENCODE 50** annotation | `ftp.ensembl.org/pub/release-116/gtf/homo_sapiens/`, `gencode.v50.annotation.gtf.gz` | 135 + 119 MB | millions of features | Ensembl: "no restrictions"; GENCODE statement not found |
| **GTEx v10** expression | `gs://adult-gtex/bulk-gex/v10/rna-seq/` gene TPM 2.1 GiB; eQTL/sQTL 4.3 GiB | 39 GiB | 59 k genes x 19.6 k samples = 1.2 B (est.) | **no license text found** - confirm first; genotypes are dbGaP (out) |
| **GTDB** R232 | `data.gtdb.ecogenomic.org/releases/latest/bac120_metadata.tsv.gz` | 276 MB | 901,341 genomes | CC BY-SA 4.0; overlaps `ncbi_genomes` |
| Reactome, Rhea, BioGRID | `reactome.org/download/current/`, `ftp.expasy.org/databases/rhea/tsv/`, `BIOGRID-ALL-LATEST.tab3.zip` | small (118 MB for BioGRID) | millions | CC0 / CC BY 4.0 / MIT |

The variation tables are where schema matters most: one row per (phenotype, variant) with the six
ancestries as columns for Pan-UKB; for 1000 Genomes either a variants table with a packed
6,404-bit haplotype column (~73 M rows) or a sparse table of non-reference genotypes
(~14-15 B rows, est.). Never variants x samples dense.

## Tier 3 - possible, low priority or redundant

- **BLAST databases** (`ftp.ncbi.nlm.nih.gov/blast/db/`): nt 133.6 M sequences / 1015 GiB, nr 1.21 B
  / 380 GiB, core_nt 245 GiB, weekly. Binary format needing `blastdbcmd`, and derived from
  GenBank/RefSeq. `blast/db/FASTA` is dead since April 2024. The ~40
  `<db>-{nucl,prot}-metadata.json` files make a tiny catalogue table if wanted.
- **ENA** portal: read_run 45.2 M (mirrors SRA), sample 56.9 M, sequence 318.7 M; streams TSV via
  `/ena/portal/api/search?result=sample&fields=all&limit=0`. The sample table is the distinct part.
- **FinnGen R12/R13** (`gs://finngen-public-data-r13/summary_stats/`, 1.81 TiB, ~53 B rows): "freely
  used" but "not intended to serve as a basis for product development"; no redistribution grant.
- **GWAS Catalog full summary statistics**: 162,542 harmonised files, ~52 TiB (est.), ~1-2 T rows;
  CC0 unless the study page says otherwise - would need per-study license checks.
- **HPRC release 2** (`s3://human-pangenomics`, CC0): 465 assemblies; graph-decomposed VCFs 7 GiB.
- **UCSC hg38** `goldenPath/hg38/database/`: 2,960 tables, 165 GiB; mixed provenance, take only
  UCSC-computed tables (rmsk, simpleRepeat, cpgIslandExt, chains).
- **Pfam 39** regions (7.9 GB, CC0; overlaps InterPro), **Rfam 15.1** (120 MB, CC0).
- **NCBI GEO** RNA-seq counts (`geo/rnaseq_counts/`, ~25 GB, ~30 k series); no bulk metadata dump
  (GEOmetadb stopped 2024-03).
- **IntAct** (11.6 GB MITAB), **WikiPathways**: license statement not verified.
- **BV-BRC**: 17.1 M genomes, 18.0 M AMR rows via API; FTP timed out from here, license not
  verified, much of the AMR is model predictions.

## Non-commercial - publishable under their own terms

- **ARCHS4** (`s3.dev.maayanlab.cloud/archs4/files/human_gene_v2.latest.h5` 64 GB, mouse 52 GB):
  uniformly processed RNA-seq counts for every public GEO/SRA sample. *"All data is free to use for
  non-commercial purposes. For commercial use please contact MSIP."*
- **CARD** (antibiotic resistance, 4.4 MB + 1.8 GB variants): *"Use or reproduction ... by any
  commercial organization ... is prohibited, except with written permission of McMaster
  University"* - stricter than NC; redistributing it would need that permission. Treat as blocked.
- **gnomAD's SpliceAI field** (above).

## Closed

KEGG, DrugBank, COSMIC, OMIM, GISAID, UK Biobank individual data, dbGaP (GTEx genotypes).

## From the 2026-11-11 survey, still unloaded

UniProt Swiss-Prot 700 MB / TrEMBL 110 GB (154.2 M entries, CC BY 4.0); ClinVar
`variant_summary.txt.gz` 438 MB; dbSNP full VCF 28 GB; PDB `entries.idx` + `pdb_seqres` (CC0);
STRING links 129 GB (CC BY 4.0); ChEMBL 37 (CC BY-SA 3.0); InterPro `protein2ipr` 13 GB; GWAS
Catalog associations (now `ebi.ac.uk/gwas/api/v2/studies/download?fileType=ASSOCIATION`); Gene
Ontology; NCBI `gene_info` 1.5 GB.

## Suggested order

1. `ncbi_virus` (metadata + sequences) - small, daily, exactly the "viruses" gap.
2. `sra` run metadata + Logan stats - one `s3()` read each, 45 M and 38 M rows.
3. `uniprot` + `alphafold` (+ AFDB clusters) - the protein anchor.
4. `clinvar` + `gnomad` - human variation; dbSNP after.
5. `esm_atlas`, `rnacentral`, `pathogen_detection`.
6. `open_targets`, `human_protein_atlas`, `encode` catalogue, `reactome`/`rhea`/`biogrid`.
7. The big ones with a schema decision: `thousand_genomes`, `pan_ukb`, `mgnify`, `genbank`.
