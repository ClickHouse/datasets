#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows ncbi_assemblies 3000000
assert_min_rows ncbi_taxonomy   2000000
assert_min_rows ncbi_checkm      500000
assert_min_rows ncbi_ani         500000
assert_min_rows ncbi_fcs         500000
assert_min_rows ncbi_species_genome_size 5000    # the file is ~7,200 species, not one per taxon
assert_fresh ncbi_assemblies retrieved_at '3 DAY'
assert_fresh ncbi_taxonomy   retrieved_at '3 DAY'

# The reference genomes everyone knows, one per kingdom of the usual suspects. If an accession this
# famous is missing, the file was truncated rather than changed.
assert_query "the human reference genome is here" "
    SELECT count() >= 1 FROM \`$DB\`.ncbi_assemblies
    WHERE assembly_accession LIKE 'GCF_000001405.%' AND source = 'refseq'"
assert_query "E. coli K-12 MG1655 is here" "
    SELECT count() >= 1 FROM \`$DB\`.ncbi_assemblies WHERE assembly_accession LIKE 'GCF_000005845.%'"

# GCA is GenBank's prefix and GCF is RefSeq's - the one invariant in the whole accession scheme.
# Getting this wrong would mean the four files were loaded under the wrong `source`.
assert_query "GenBank accessions are GCA_ and RefSeq are GCF_" "
    SELECT countIf(source = 'genbank' AND NOT startsWith(assembly_accession, 'GCA_'))
         + countIf(source = 'refseq'  AND NOT startsWith(assembly_accession, 'GCF_')) = 0
    FROM \`$DB\`.ncbi_assemblies"

# RefSeq is a curated subset of GenBank, so it must be the smaller of the two.
assert_query "RefSeq is smaller than GenBank" "
    SELECT countIf(source = 'refseq') < countIf(source = 'genbank') FROM \`$DB\`.ncbi_assemblies"

assert_query "both the current and the withdrawn archives loaded" "
    SELECT countIf(historical) > 100000 AND countIf(NOT historical) > 2000000
    FROM \`$DB\`.ncbi_assemblies"

# 'na' must have become NULL, not zero. A genome of length zero is the failure this catches, and it
# is the one mistake that would quietly ruin every size statistic in the table.
assert_query "genome sizes are missing rather than zero" "
    SELECT countIf(genome_size = 0) = 0 FROM \`$DB\`.ncbi_assemblies"
# Not "= 0": CheckM genuinely reports 0.00 for a handful of assemblies it recovered nothing from,
# and the source file has no 'na' in this column at all - all 764,701 rows are numeric, 7 of them
# zero. So the check is that zeros stay rare. If NCBI ever starts writing 'na' here and the cast
# turns it into zero instead of NULL, that count jumps by orders of magnitude and this catches it.
assert_query "CheckM zero completeness stays a handful, not an 'na' cast to zero" "
    SELECT countIf(completeness = 0) < 100 FROM \`$DB\`.ncbi_checkm"

assert_query "CheckM completeness is a percentage" "
    SELECT min(completeness) >= 0 AND max(completeness) <= 100 FROM \`$DB\`.ncbi_checkm
    WHERE completeness IS NOT NULL"
# Contamination can exceed 100 - two whole genomes in one assembly is 100% contamination and more
# is possible - so only the lower bound is a real check.
assert_query "CheckM contamination is not negative" "
    SELECT min(contamination) >= 0 FROM \`$DB\`.ncbi_checkm WHERE contamination IS NOT NULL"
assert_query "ANI is a percentage" "
    SELECT min(best_match_type_ani) >= 0 AND max(best_match_type_ani) <= 100
    FROM \`$DB\`.ncbi_ani WHERE best_match_type_ani IS NOT NULL"

# The three domains of cellular life. Deliberately not four: NCBI puts a virus's *realm* in this
# field, not the word Viruses, so asserting on it would fail against correct data - see the column
# comment in ncbi_taxonomy.sql.
assert_query "the taxonomy has all three domains of cellular life" "
    SELECT count() = 3 FROM (
        SELECT DISTINCT superkingdom FROM \`$DB\`.ncbi_taxonomy
        WHERE superkingdom IN ('Bacteria', 'Archaea', 'Eukaryota'))"
assert_query "viruses are under their realms, below taxid 10239" "
    SELECT count() > 100000 FROM \`$DB\`.ncbi_taxonomy WHERE superkingdom = 'Riboviria'"
assert_query "Viruses is the acellular root and is not a superkingdom value" "
    SELECT (SELECT count() FROM \`$DB\`.ncbi_taxonomy WHERE taxid = 10239 AND name = 'Viruses') = 1
       AND (SELECT count() FROM \`$DB\`.ncbi_taxonomy WHERE superkingdom = 'Viruses') = 0"
assert_query "Homo sapiens is taxid 9606 and a species" "
    SELECT count() = 1 FROM \`$DB\`.ncbi_taxonomy
    WHERE taxid = 9606 AND name = 'Homo sapiens' AND rank = 'species'"
# The join that the whole dataset exists to make. If taxids were loaded into the wrong column this
# collapses, and nothing else would notice.
assert_query "most assemblies resolve to a taxon" "
    SELECT countIf(t.taxid = 0) / count() < 0.01
    FROM \`$DB\`.ncbi_assemblies a LEFT JOIN \`$DB\`.ncbi_taxonomy t ON t.taxid = a.species_taxid
    WHERE NOT a.historical"
# Bacteria dominate the archive by a wide margin; if they do not, `group` was mis-parsed.
assert_query "bacteria are most of the archive" "
    SELECT countIf(\`group\` = 'bacteria') / count() > 0.5
    FROM \`$DB\`.ncbi_assemblies WHERE source = 'genbank' AND NOT historical"
monitor_finish
