# STRING — protein association networks for 12,535 organisms

STRING scores how likely two proteins are to be functionally associated — binding each other,
taking part in the same pathway, being co-regulated — by combining every kind of evidence:
experiments, curated databases, co-expression, conserved genomic neighbourhood, gene fusions,
phylogenetic co-occurrence and text mining of the literature, with evidence transferred between
organisms by homology. Version 12.0 covers 59 million proteins of 12,535 organisms and scores
some twenty billion pairs.

## Tables

| Table | Description |
|---|---|
| `string_links` | every scored pair, with each evidence channel and the combined score (0-1000) |
| `string_physical_links` | the physical subnetwork: pairs evidenced to bind or share a complex |
| `string_proteins` | every protein: preferred name, length, annotation |
| `string_sequences` | every protein's sequence |
| `string_aliases` | other names of every protein: UniProt, Ensembl, RefSeq, gene symbols ... |
| `string_species` | the organisms, core or periphery |
| `string_files` | the ledger of files loaded |

Proteins are `<taxon>.<locus>` (`9606.ENSP00000269305` is human TP53); every table carries
`tax_id` first in its sort key, so one organism is a narrow range. Each pair appears twice in
`string_links`, as A-B and B-A. A combined score of 400 is STRING's medium confidence, 700 high,
900 highest. Map other identifiers in through `string_aliases`.

## Where it comes from

[stringdb-downloads.org/download](https://stringdb-downloads.org/download/), the v12.0 files: the
full links (214 GB, all channels; the plain and detailed links files are subsets), physical links,
info, sequences, aliases and species. The server gives about 4.5 MB/s here, so the links stream
for about thirteen hours; it resumes after an interruption from the rows already staged.

## Licence

CC BY 4.0. Cite Szklarczyk et al., *The STRING database in 2023*, Nucleic Acids Research.

## Updates

None: v12.0 is a frozen release. A new version is loaded by hand.
