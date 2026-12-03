# RefSeq — NCBI's reference genomes, transcripts and proteins, parsed

RefSeq is NCBI's curated, non-redundant set of reference sequences: for every organism with a
reference genome, its chromosomes and contigs with full annotation, every annotated transcript, and
every protein. Release 238 (November 2026): 64.9 million genomic records (6.7 trillion bases),
88.3 million RNAs and 514.5 million proteins from 186,000 taxa. Where GenBank is the archive of
what was submitted, RefSeq is the cleaned-up reference that genome browsers, BLAST's
`refseq_*` databases and most annotation pipelines are built on.

## Tables

| Table | Rows | Description |
|---|---|---|
| `refseq_genomic` | 65 M | genomic records (NC_ chromosomes, NZ_/NW_/NT_ contigs and scaffolds, NG_ gene regions) and WGS master records |
| `refseq_rna` | 88 M | transcripts: NM_/NR_ curated, XM_/XR_ predicted |
| `refseq_protein` | 515 M | proteins: NP_/XP_/YP_/AP_, and WP_ non-redundant bacterial proteins |
| `refseq_files` | ~5,500 | the ledger: each release flat file loaded |

The same columns as [`genbank_records`](../genbank/) (lib/bio/gbk.sh). Protein records are
GenPept: `length` is in amino acids, `dbsource` names the nucleotide record the protein is coded
by, and the features are Protein, Region (domains), Site, CDS and friends. Join a protein to its
transcript through `dbsource` or the CDS feature's qualifiers, and any sequence to the other
sequence tables through `sequence_md5`.

## Where it comes from

The release flat files at [ftp.ncbi.nlm.nih.gov/refseq/release/complete](https://ftp.ncbi.nlm.nih.gov/refseq/release/complete/)
(`*.genomic.gbff.gz`, `*.rna.gbff.gz`, `*.protein.gpff.gz`, `wp_protein.*.gpff.gz`,
`wgs_mstr.gbff.gz`), streamed through `lib/bio/gbk2tsv` and parsed in SQL. The FASTA (`.fna`,
`.faa`) and ASN.1 (`.bna`) files of the release hold the same records and are not read. The
monitor checks each table against the accession counts and total lengths in the release's own
statistics file.

## License

Public domain (NCBI places no restrictions on the use or distribution of RefSeq).

## Updates

A release every two months; loading one is days of work and is done by hand.
