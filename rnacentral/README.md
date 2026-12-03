# RNAcentral — every non-coding RNA sequence, from 59 expert databases

RNAcentral merges the non-coding RNA world into one catalogue: ribosomal RNAs from SILVA and
ENA, tRNAs from GtRNAdb, microRNAs from miRBase, long non-coding RNAs from LncBook and Ensembl,
snoRNAs, ribozymes, riboswitches, RNA structures from PDBe — 61 million unique sequences in
release 28 (October 2026), each with the 284 million records in 59 expert databases that describe
it, their species and RNA types.

## Tables

| Table | Rows | Description |
|---|---|---|
| `rnacentral_sequences` | ~61 M active + inactive | one row per unique sequence (URS id) |
| `rnacentral_xrefs` | ~284 M | one row per expert-database record of a sequence, with species and RNA type |
| `rnacentral_releases` | one per load | which release each table holds |

A URS id stands for one exact sequence regardless of where it is found; the species-specific ids
RNAcentral shows on its website are `<urs>_<tax_id>`, i.e. a row of `rnacentral_xrefs`. Sequences
are in DNA letters (T, not U), as RNAcentral distributes them. Retired sequences are kept with
`active = false`.

## Where it comes from

[ftp.ebi.ac.uk/pub/databases/RNAcentral/current_release](https://ftp.ebi.ac.uk/pub/databases/RNAcentral/current_release/):
`sequences/rnacentral_active.fasta.gz`, `rnacentral_inactive.fasta.gz` and
`id_mapping/id_mapping.tsv.gz`; checked against the counts in the release notes. Not loaded: genome
coordinates, GO annotations, Rfam matches and secondary structures.

## License

*"All RNAcentral data are freely available under the Creative Commons Zero license (CC0)."*

## Updates

Weekly check of the release notes; a reload when RNAcentral publishes a new release (a few times a
year).
