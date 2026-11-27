# BLAST databases — the search space of NCBI BLAST, as tables

NCBI publishes the databases its BLAST service searches — `nt` (all nucleotide sequences), `nr`
(all non-redundant proteins), and dozens of focused ones: RefSeq proteins and RNAs, Swiss-Prot,
PDB, 16S and ITS ribosomal sequences, patents, transcriptome assemblies, environmental samples,
representative genomes — in BLAST's own binary format. Here they are unpacked into rows, so the
same search space can be queried, joined and searched with SQL.

## Tables

| Table | Description |
|---|---|
| `blast_sequences` | one row per database entry (a distinct sequence), with every accession, taxid and title it stands for |
| `blast_databases` | NCBI's catalogue of the databases: description, size, last update, and whether loaded |
| `blast_volumes` | the ledger: each volume loaded, with its entry count |

A non-redundant database such as `nr` has one entry per distinct sequence and lists every record
that shares it: `accessions`, `tax_ids` and `titles` are parallel arrays — `nr` holds 1.21 billion
entries standing for many more records. `sequence_md5` joins entries to the same sequences in
UniProt, RefSeq, GenBank, PDB and the other tables.

**Not loaded** (their sequences are all in a database that is): `core_nt` and the `nt_euk`,
`nt_prok`, `nt_viruses` and `nt_others` partitions of `nt`, and `clustered_nr` (cluster
representatives of `nr`). Their catalogue rows are in `blast_databases`.

## Where it comes from

[ftp.ncbi.nlm.nih.gov/blast/db](https://ftp.ncbi.nlm.nih.gov/blast/db/): every volume
`<db>.NNN.tar.gz`, unpacked in memory and dumped with NCBI's `blastdbcmd` — deflines and FASTA,
joined on the entry's ordinal id — and checked against `blastdbcmd -info`. About 1.6 TB of
archives; the load runs for days and resumes by volume.

## Licence

Public domain (NCBI policy).

## Updates

NCBI rebuilds the large databases weekly. Reloading them is not automated; `blast_databases`
records when each was last updated at the source.
