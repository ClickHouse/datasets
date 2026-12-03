# GenBank — the public archive of nucleotide sequences, parsed

GenBank is the archive every published DNA and RNA sequence is deposited in: 270 million records
and 9.4 trillion bases in release 274 (October 2026), from 500,000 organisms, accumulated since
1982. This is the whole release, every division, parsed from the flat files into a table — each
record with its organism and lineage, references, links to BioProject/BioSample/SRA, its feature
table (genes, coding sequences and their protein translations, RNAs, regulatory elements,
variations, sources), and the sequence. The point is that all of it can be queried, and the
sequences searched, in SQL.

## Tables

| Table | Rows | Description |
|---|---|---|
| `genbank_records` | ~270 M + CON | one row per GenBank record of the release |
| `genbank_files` | ~9,600 | the ledger: each release file loaded, with its header's record and base counts |

The columns are shared with [`refseq`](../refseq/) (lib/bio/gbk.sh). The feature table is
`features Array(Tuple(key, location, qualifiers Array(Tuple(name, value))))`: `ARRAY JOIN
features AS f` gives one row per feature, and `arrayFirst(q -> q.name = 'translation',
f.qualifiers).value` a CDS's protein. Sequences are upper case; `sequence_md5` matches the same
sequence in `ncbi_virus`, `refseq_*` and the other sequence tables.

Sorted by `(division, organism, accession)`: one division or one organism is a narrow range, and
related sequences sit together, which is what makes them compress (about 4x for DNA). A single
accession is found through a bloom filter. The divisions are BCT (bacteria), VRL (viruses), PHG
(phages), PLN (plants and fungi), INV (invertebrates), VRT (other vertebrates), MAM (other
mammals), ROD (rodents), PRI (primates), ENV (environmental samples), PAT (patents), and the
high-throughput ones: EST, GSS, HTG, HTC, TSA, STS; CON records describe how larger sequences
are assembled from others and have no bases of their own.

## Searching sequences

Every query here is a scan narrowed by the sort key, which in a column store reads only the
columns named. `position(sequence, 'GAATTC')` finds an exact site, `match(sequence, '...')` a
degenerate one, `countSubstrings` counts occurrences; `queries/` has a restriction-site census,
a codon usage table built from CDS features, a protein search over CDS translations, and a
BLAST-style seed search. `ngramDistance` gives an alignment-free similarity between sequences.

## Where it comes from

The release flat files at [ftp.ncbi.nlm.nih.gov/genbank](https://ftp.ncbi.nlm.nih.gov/genbank/),
~9,600 `gb<division><n>.seq.gz` files, 3.7 TiB, streamed through `lib/bio/gbk2tsv` (a small C
converter that groups each record's lines into one row) and parsed in SQL. Every file is checked
against the record count in its own header before it is recorded as loaded.

**Not included:** the WGS, TSA and TLS projects — 6.7 billion more records, 56 trillion bases of
whole-genome-shotgun contigs and assembled transcriptomes — which GenBank distributes per project
under `genbank/wgs` rather than in the release; and the daily incremental updates between
releases.

## License

Public domain: *"NCBI itself places no restrictions on the use or distribution of the data
contained therein."* Some submitters claim patent or other rights in their sequences — the PAT
division consists of sequences from patents.

## Updates

GenBank releases every two months. Loading a release is days of work; it is done by hand (empty
the table, run populate), not by a schedule.
