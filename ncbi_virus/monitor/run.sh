#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# 15.2 M on 2026-11-27, growing by about a million a year.
assert_min_rows ncbi_virus 15000000

# The load replaces the table, so the newest ledger row must describe exactly what is in it.
assert_query "the newest load's row count matches the table" "
    SELECT (SELECT sequences FROM \`$DB\`.ncbi_virus_snapshots FINAL ORDER BY loaded_at DESC LIMIT 1)
         = (SELECT count() FROM \`$DB\`.ncbi_virus)"
# Weekly reload of files NCBI rebuilds daily: two weeks of slack catches an updater that stopped.
assert_query "the loaded FASTA is less than two weeks old" "
    SELECT max(fasta_modified) >= now() - INTERVAL 14 DAY FROM \`$DB\`.ncbi_virus_snapshots FINAL"

assert_unique ncbi_virus accession

# The two files are published on different days, so a few thousand of the newest sequences have
# no metadata yet (5,441 of 1.3 M in a 2026-11-27 sample) and a few metadata rows may lack their
# sequence. More than that is a join on the wrong key or a truncated file, not lag.
assert_query "almost every row has metadata" "
    SELECT countIf(sequence_type = '') / count() < 0.01 FROM \`$DB\`.ncbi_virus"
assert_query "almost every row has a sequence" "
    SELECT countIf(sequence_md5 = MD5('')) / count() < 0.001 FROM \`$DB\`.ncbi_virus"
assert_query "sequence types are GenBank and RefSeq" "
    SELECT countIf(sequence_type NOT IN ('GenBank', 'RefSeq', '')) = 0 FROM \`$DB\`.ncbi_virus"

# The metadata CSV is read positionally. If NCBI reordered its columns, these would hold the wrong
# fields: genome types in molecule_type, completeness words in completeness, dates in release_date.
assert_query "molecule types look like genome types" "
    SELECT countIf(molecule_type IN ('ssRNA(+)', 'ssRNA(-)', 'dsDNA')) / countIf(molecule_type != '') > 0.8
    FROM \`$DB\`.ncbi_virus"
assert_query "completeness is complete or partial" "
    SELECT countIf(completeness NOT IN ('complete', 'partial', '')) = 0 FROM \`$DB\`.ncbi_virus"
assert_query "release dates were parsed" "
    SELECT countIf(sequence_type != '' AND release_date IS NULL) = 0 FROM \`$DB\`.ncbi_virus"
assert_query "the oldest release is from GenBank's early years" "
    SELECT min(release_date) BETWEEN '1980-01-01' AND '1990-12-31' FROM \`$DB\`.ncbi_virus"

# The stated length must be the sequence's. length() reads only the string sizes, not the bases,
# so this covers the whole table in about a second. Not zero: NCBI's bulk FASTA itself carries a
# few sequences that differ from the record - 77 of 15.2 M on 2026-11-27, e.g. OQ352141.1, which is
# 183,466 bp at NCBI and in the metadata but 6,942 bp in AllNucleotide.fa. A misaligned join would
# disagree on most rows, not on a hundred.
assert_query "stated lengths match the sequences (all but NCBI's few)" "
    SELECT countIf(sequence != '' AND length != length(sequence)) < 500 FROM \`$DB\`.ncbi_virus"

# The SARS-CoV-2 reference genome, Wuhan-Hu-1: 29,903 nt, deposited as MN908947.3 and copied
# into RefSeq as NC_045512.2. The two must be byte-identical - which checks the sequence column
# against the metadata, the MD5, and that GenBank and RefSeq records both made it in.
assert_query "Wuhan-Hu-1 is here, 29,903 nt, in the right species" "
    SELECT length = 29903 AND length(sequence) = 29903 AND startsWith(sequence, 'ATTAAAGGTTTATACC')
       AND species = 'Betacoronavirus pandemicum'
    FROM \`$DB\`.ncbi_virus WHERE family = 'Coronaviridae' AND accession = 'MN908947.3'"
assert_query "the RefSeq SARS-CoV-2 reference is identical to MN908947.3" "
    SELECT uniqExact(sequence_md5) = 1 AND count() = 2
    FROM \`$DB\`.ncbi_virus WHERE family = 'Coronaviridae' AND accession IN ('MN908947.3', 'NC_045512.2')"
# 9.2 M SARS-CoV-2 sequences in 2026-11; the pandemic archive does not shrink.
assert_query "the SARS-CoV-2 archive is complete" "
    SELECT count() > 9000000 FROM \`$DB\`.ncbi_virus WHERE species = 'Betacoronavirus pandemicum'"

monitor_finish
