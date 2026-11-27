# InterPro — protein families, domains and sites, matched to every UniProt protein

InterPro classifies proteins into families and predicts their domains and functional sites by
scanning every UniProtKB sequence with the signatures of thirteen member databases — Pfam, CDD,
PANTHER, PROSITE, SMART, CATH-Gene3D, SUPERFAMILY, NCBIfam, PIRSF, PRINTS, HAMAP, SFLD and
AntiFam — and integrating equivalent signatures into InterPro entries. These tables hold the
entries and their hierarchy, the GO terms InterPro assigns to them, and all 1.17 billion matches.

## Tables

| Table | Rows | Description |
|---|---|---|
| `interpro_matches` | 1.17 B | one row per signature match location on a UniProtKB protein |
| `interpro_entries` | ~49 k | InterPro entries: accession, type, name |
| `interpro_hierarchy` | | parent-child edges between entries |
| `interpro_go` | | GO terms per entry (interpro2go) |
| `interpro_files` | 58 | the ledger: each release Parquet file loaded, with its manifest row count |

`interpro_matches` is sorted by (signature database, signature, protein): everything one Pfam
family matches is a narrow range. Join to `uniprot_proteins` on `protein_accession = accession`.

## Where it comes from

The release's Parquet files at
[ftp.ebi.ac.uk/pub/databases/interpro/current_release/parquet](https://ftp.ebi.ac.uk/pub/databases/interpro/current_release/parquet/),
each checked against the row count in the release manifest, plus `entry.list`,
`short_names.dat`, `ParentChildTreeFile.txt` and `interpro2go`. Not loaded: `match_complete.xml`,
the UniParc matches (411 GB) and `sites.xml`.

## Licence

CC0. Cite Blum et al., *InterPro: the protein sequence classification resource in 2025*, Nucleic
Acids Research.

## Updates

InterPro releases every eight weeks; a new release is loaded by hand (empty the matches, run
populate).
