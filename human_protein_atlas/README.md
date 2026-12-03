# Human Protein Atlas — where every human gene is expressed, at RNA and protein level

The Human Protein Atlas maps all human protein-coding genes across the body: RNA expression in
every tissue, brain region, blood immune cell, single cell type and in a thousand cell lines;
protein expression in tissues by immunohistochemistry, scored by pathologists; and where in the
cell each protein sits, from immunofluorescence imaging.

## Tables

| Table | Description |
|---|---|
| `hpa_genes` | one row per gene: classification, specificity, evidence, location; `doc` holds the full record |
| `hpa_rna_expression` | one row per (dataset, gene, sample) across seven RNA datasets (`dataset` column) |
| `hpa_transcript_expression` | one row per (transcript, tissue sample): TPM, estimated counts, nTPM |
| `hpa_ihc` | one row per (gene, tissue, cell type): IHC staining level and reliability |
| `hpa_subcellular` | one row per gene: main and additional subcellular locations |
| `hpa_releases` | which release each table holds |

Genes are keyed by Ensembl gene id (`ensembl`), and `hpa_genes.uniprot` joins to UniProt. The
expression values are the Atlas's normalised ones (`normalized`: nTPM for tissue and cell-line
RNA-seq, nCPM for single-cell data).

## Where it comes from

[proteinatlas.org/download](https://www.proteinatlas.org/about/download): `proteinatlas.json.gz`
and the `tsv/*.tsv.zip` tables, each read positionally after a header check. Not loaded: the
cancer and pathology data, the mouse and pig brain atlases, and the image archives.

## License

*"The Human Protein Atlas is licensed under the Creative Commons Attribution 4.0 International
License for all copyrightable parts of our database."* Cite Uhlén et al., *Tissue-based map of the
human proteome*, Science 2015.

## Updates

Weekly check; a full reload when a new release appears (about yearly).
