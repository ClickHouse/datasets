#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# RefSeq's own release statistics for the complete/ directory are the reference: accessions and
# total length per molecule type. Fetched each time, for the release the tables hold.
STATS="$(curl -fsS "https://ftp.ncbi.nlm.nih.gov/refseq/release/release-statistics/" \
         | grep -oE 'RefSeq-release[0-9]+\.[0-9]+\.stats\.txt' | sort -u | tail -1)"
S="$(curl -fsS "https://ftp.ncbi.nlm.nih.gov/refseq/release/release-statistics/$STATS" | awk '/^Directory: complete/{p=1} p' | head -12)"
want() { awk -v k="$1" -F'\t' '$2 == k":" || $2 == k {print $(NF-1) "\t" $NF}' <<<"$S" | head -1; }
check() { # <table> <stats label> [<extra records: the WGS masters, which have no length>]
    local w n l extra="${3:-0}"
    w="$(want "$2")"; n="${w%%$'\t'*}"; l="${w##*$'\t'}"
    if [ -z "$n" ]; then monitor_fail "$1: no '$2' line in $STATS"; return; fi
    assert_query "$1: $n records (+$extra) and $l bases/residues, as $STATS states" "
        SELECT uniqExact(accession) = $n + $extra AND sum(length) = $l
        FROM (SELECT accession, any(length) AS length FROM \`$DB\`.$1 GROUP BY accession)"
}
wgs="$(want 'Wgs master')"
check refseq_genomic Genomic "${wgs%%$'\t'*}"
check refseq_rna RNA
check refseq_protein Protein

assert_query "proteins name their coding nucleotide record" "
    SELECT countIf(dbsource = '') / count() < 0.01 FROM \`$DB\`.refseq_protein WHERE startsWith(accession, 'NP_')"
# Human TP53: the curated mRNA and protein (NM_000546, NP_000537), 393 amino acids.
assert_query "NP_000537 is human p53, 393 aa" "
    SELECT count() >= 1 AND any(length) = 393 AND any(organism) = 'Homo sapiens'
    FROM \`$DB\`.refseq_protein WHERE primary_accession = 'NP_000537'"
monitor_finish
