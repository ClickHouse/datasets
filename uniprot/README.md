# UniProt — every known protein sequence, with what is known about it

UniProtKB is the world's protein catalogue: 154 million protein sequences from every organism
ever sequenced, each with its name, gene, organism and lineage, and as much annotation as is
known — function, catalytic activity, subcellular location, disease involvement, sequence
features from domains to single modified residues, and cross-references to some two hundred other
databases. Swiss-Prot, 0.4% of it, is reviewed by curators; TrEMBL, the rest, is annotated
automatically. Plus UniRef, the same sequences clustered at 100%, 90% and 50% identity.

## Tables

| Table | Rows | Description |
|---|---|---|
| `uniprot_proteins` | ~154 M | one row per UniProtKB entry, parsed from the release flat files |
| `uniprot_idmapping` | ~154 M | UniProt's mapping of each entry to UniRef, UniParc, Gene, RefSeq, Ensembl, PDB, OMIM ... |
| `uniref_clusters` | ~394 M | UniRef100/90/50 clusters with their representative sequence |
| `uniprot_releases` | one per load | which release each table holds |

`uniprot_proteins` keeps an entry as one row. The structured parts are arrays of tuples —
`cross_references` (database, id, extra), `features` (type, location, qualifiers),
`comment_topics` (topic, text) — opened with `ARRAY JOIN` when a query needs them. The source
text of the description, comments and references is kept too, for anything not extracted.

Sorted `(reviewed, tax_id, accession)`: Swiss-Prot alone, or one organism, is a narrow range. A
single accession is found through a bloom filter: `WHERE accession = 'P04637'`.

`sequence_md5` is the MD5 of the sequence, as in `uniref_clusters`, `esm_atlas_hq_clusters`
and the RNA and virus tables (`MD5(sequence)` gives it for `alphafold_models`) — identical sequences across
datasets join on it.

## Where it comes from

The current release at [ftp.uniprot.org](https://ftp.uniprot.org/pub/databases/uniprot/current_release/):
`uniprot_sprot.dat.gz` and `uniprot_trembl.dat.gz` (the complete flat files, 110 GB compressed),
`idmapping_selected.tab.gz`, and `uniref{100,90,50}.fasta.gz`. Everything streams from the FTP
through `lib/bio/embl2tsv` (a small C converter that groups flat-file lines into one row per
entry, one column per line code) and is parsed field by field in SQL. Each load is checked against
the entry and cluster counts in the release notes before it replaces the table.

UniParc (1.26 billion sequences, the archive of every protein sequence ever seen) and the UniRef
member lists (in the 140 GB of UniRef XML) are not loaded; UniRef membership of UniProtKB entries
is in `uniprot_idmapping`.

## Licence

[CC BY 4.0](https://www.uniprot.org/help/license): *"Copyrighted by the UniProt Consortium ...
Distributed under the Creative Commons Attribution (CC BY 4.0) License"*. Cite The UniProt
Consortium, *UniProt: the Universal Protein Knowledgebase*, Nucleic Acids Research.

## Updates

UniProt releases every eight weeks. Weekly, Sunday 02:00 UTC: one request for `relnotes.txt`,
and a full reload of each table when the release has moved on.
