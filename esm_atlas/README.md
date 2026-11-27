# ESM Metagenomic Atlas — 774 million predicted protein structures from environmental DNA

Meta's ESM Metagenomic Atlas predicted a 3D structure for every protein in MGnify, the EBI's
catalogue of proteins found by sequencing soil, ocean, gut and other microbial communities — 774
million of them, folded with the ESMFold language model in 2022-23. Most come from organisms that
have never been cultured; a large share resemble no protein of known structure.

## Tables

| Table | Rows | Description |
|---|---|---|
| `esm_atlas_structures` | 773,846,840 | one row per MGnify protein: length and the confidence of its predicted fold |
| `esm_atlas_hq_clusters` | ~37 M | the high-confidence structures clustered at 30% identity, one representative each, with its sequence |

`plddt` and `ptm` are on a 0-1 scale (AlphaFold's pLDDT is 0-100). The atlas calls a structure high
quality at pLDDT > 0.7 and pTM > 0.7. The structures themselves are served at
`https://api.esmatlas.com/fetchPredictedStructure/<id>`. `id` is the MGnify protein id (MGYP),
the same id MGnify uses.

## Where it comes from

Meta's public CDN: `esmatlas/v2023_02/metadata-rc2.parquet` (16.9 GB) and
`esmatlas/v0/highquality_clust30/highquality_clust30.fasta` (8 GB), from
[github.com/facebookresearch/esm](https://github.com/facebookresearch/esm). Not loaded: the
structures (15 TB of PDB files for v0) and the ESM-2 embeddings.

## Licence

*"ESM Metagenomic Atlas ... data is available under a CC BY 4.0 license for academic and commercial
use."* Cite Lin et al., *Evolutionary-scale prediction of atomic-level protein structure with a
language model*, Science 2023.

## Updates

None: the atlas is a frozen release.
