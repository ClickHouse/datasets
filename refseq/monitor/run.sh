#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# RefSeq's own release statistics for the complete/ directory are the reference: accessions and
# total length per molecule type. Fetched each time, for the release the tables hold.
STATS="$(curl -fsS "https://ftp.ncbi.nlm.nih.gov/refseq/release/release-statistics/" \
         | grep -oE 'RefSeq-release[0-9]+\.[0-9]+\.stats\.txt' | sort -u | tail -1)"
S="$(curl -fsS "https://ftp.ncbi.nlm.nih.gov/refseq/release/release-statistics/$STATS" | awk '/^Directory: complete/{p=1} p && n++ < 12')"
# (awk stops by itself: a head that closes the pipe early kills the script with SIGPIPE, exit 141.)
want() { awk -v k="$1" -F'\t' '$2 == k":" || $2 == k {print $(NF-1) "\t" $NF; exit}' <<<"$S"; }
# WGS master records (NZ_ABCD00000000) summarise a whole-genome-shotgun project; RefSeq's statistics
# count them on a line of their own and leave them out of the totals, though their LOCUS line states
# the project's length (484,775 masters, 2.1 T bp in release 238).
MASTER="match(accession, '^[A-Z]{2}_[A-Z]{4,6}0{8,9}(\\.[0-9]+)?\$')"
check() { # <table> <stats label> [<condition>]
    local w n l cond="${3:-1}"
    w="$(want "$2")"; n="${w%%$'\t'*}"; l="${w##*$'\t'}"
    if [ -z "$n" ]; then monitor_fail "$1: no '$2' line in $STATS"; return; fi
    # count() and sum() over FINAL rather than uniqExact(): 514 M accessions do not fit the
    # per-query memory limit, and FINAL merges duplicate rows while streaming.
    assert_query "$1: $n records and $l bases/residues, as $STATS states" "
        SELECT count() = $n AND sum(length) = $l FROM \`$DB\`.$1 FINAL WHERE $cond"
}
check refseq_genomic Genomic "NOT $MASTER"
wgs="$(want 'Wgs master')"
assert_query "refseq_genomic: ${wgs%%$'\t'*} WGS master records, as $STATS states" "
    SELECT count() = ${wgs%%$'\t'*} FROM \`$DB\`.refseq_genomic FINAL WHERE $MASTER"
check refseq_rna RNA
check refseq_protein Protein

assert_query "proteins name their coding nucleotide record" "
    SELECT countIf(dbsource = '') / count() < 0.01 FROM \`$DB\`.refseq_protein WHERE startsWith(accession, 'NP_')"
# Human TP53: the curated mRNA and protein (NM_000546, NP_000537), 393 amino acids.
assert_query "NP_000537 is human p53, 393 aa" "
    SELECT count() >= 1 AND any(length) = 393 AND any(organism) = 'Homo sapiens'
    FROM \`$DB\`.refseq_protein WHERE primary_accession = 'NP_000537'"
monitor_finish
