# Reactome — curated biological pathways and who takes part in them

Reactome is an expert-curated knowledgebase of human biological pathways and reactions —
signalling, metabolism, the cell cycle, DNA repair, immune responses, disease — projected by
orthology to some twenty other species. These tables hold its pathways, their hierarchy, and the
mappings from genes, proteins and chemicals to the pathways and reactions they take part in.

## Tables

| Table | Description |
|---|---|
| `reactome_pathways` | every pathway: stable id, name, species |
| `reactome_hierarchy` | parent-child edges between pathways |
| `reactome_mappings` | one row per (identifier, pathway or reaction), for UniProt, Ensembl, NCBI Gene, ChEBI and Guide to Pharmacology identifiers, at three levels: `lowest`, `all_levels`, `reaction` |

Stable ids encode the species: `R-HSA-` human, `R-MMU-` mouse and so on. `evidence` is TAS for
curated human annotations and IEA for those projected to other species.

## Where it comes from

[reactome.org/download/current](https://reactome.org/download/current/), the headerless TSV
exports; the release number from Reactome's content service. Not loaded: the physical-entity
variants of the mappings, complex participants, IntAct interactions and the cross-mappings to
PubMed, OMIM and GO.

## License

CC0 (reactome.org/license). Cite Milacic et al., *The Reactome Pathway Knowledgebase 2024*,
Nucleic Acids Research.

## Updates

Weekly check of the release number; a reload with each quarterly release.
