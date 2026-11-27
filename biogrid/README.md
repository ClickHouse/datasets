# BioGRID — curated protein and genetic interactions from the literature

BioGRID curates every reported interaction between proteins and between genes from the published
literature: physical interactions (two-hybrid, affinity capture, co-crystal structures,
reconstituted complexes) and genetic ones (synthetic lethality, suppression, epistasis), for
humans, yeast, flies, worms, mice, plants and dozens more organisms — millions of interactions
from tens of thousands of papers, each row one interaction as one paper reported it.

## Tables

| Table | Rows | Description |
|---|---|---|
| `biogrid_interactions` | millions | one row per reported interaction (pair x paper x method) |
| `biogrid_releases` | one per load | which monthly release is loaded |

Interactors are identified by symbol, Entrez Gene id, BioGRID id and their UniProt/RefSeq
accessions; `experimental_system_type` is `physical` or `genetic`; `throughput` separates
small-scale experiments from high-throughput screens. An interaction is not symmetric in the
file: A-B and B-A can both appear.

## Where it comes from

`BIOGRID-ALL-LATEST.tab3.zip` from
[downloads.thebiogrid.org](https://downloads.thebiogrid.org/BioGRID/Release-Archive/), monthly,
read positionally after a header check, with the line count checked against the rows loaded.

## Licence

The MIT License (thebiogrid.org/terms). Cite Oughtred et al., *The BioGRID database*, Protein
Science 2021.

## Updates

Monthly, on the 5th; the table is replaced when the release version changes.
