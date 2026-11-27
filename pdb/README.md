# Protein Data Bank — every experimentally determined 3D structure

The Protein Data Bank is the single worldwide archive of experimentally determined structures of
proteins, nucleic acids and their complexes — 263,000 entries since 1971, from X-ray
crystallography, cryo-electron microscopy and NMR. Every drug-target structure, every ribosome,
every antibody–antigen complex that has been solved is here.

## Tables

| Table | Rows | Description |
|---|---|---|
| `pdb_entries` | ~263 k | one row per entry: classification, deposition date, what it is of, source organism, authors, resolution, method |
| `pdb_chains` | ~1.2 M | the sequence of every polymer chain of every entry |

`pdb_id` is the four-character id in upper case (`1TUP`); structures are at
`https://files.rcsb.org/download/<pdb_id>.cif`. `sequence_md5` joins chains to the same sequences in
UniProt, RefSeq, GenBank and AlphaFold (`MD5(sequence)` there).

## Where it comes from

wwPDB's derived data, [files.wwpdb.org/pub/pdb/derived_data](https://files.wwpdb.org/pub/pdb/derived_data/):
`index/entries.idx`, `pdb_entry_type.txt` and `pdb_seqres.txt.gz`, rebuilt every week after
Wednesday's release. Dates in `entries.idx` are MM/DD/YY. The atomic coordinates themselves
(the mmCIF files, ~100 GB compressed) are not loaded.

## Licence

CC0 1.0 (wwPDB data usage policy).

## Updates

Weekly, Sunday 06:00 UTC; both tables reloaded.
