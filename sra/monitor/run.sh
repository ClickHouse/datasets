#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# 45.6 M public runs and some hundreds of millions of accessions in 2026-11; both only grow.
assert_min_rows sra_runs 40000000
assert_min_rows sra_accessions 100000000

# Each table is replaced, so its newest ledger row must describe exactly what is in it. For
# sra_runs the ledger also holds the count read from the Parquet footers before the insert.
for t in sra_runs sra_accessions; do
    assert_query "$t: the newest load's row count matches the table" "
        SELECT (SELECT rows FROM \`$DB\`.sra_snapshots FINAL WHERE table_name = '$t' ORDER BY loaded_at DESC LIMIT 1)
             = (SELECT count() FROM \`$DB\`.$t)"
done
assert_query "sra_runs: the load matched the source's own row count" "
    SELECT rows = source_rows FROM \`$DB\`.sra_snapshots FINAL
    WHERE table_name = 'sra_runs' ORDER BY loaded_at DESC LIMIT 1"
assert_query "sra_runs: loaded within three days" "
    SELECT max(source_modified) >= now() - INTERVAL 3 DAY FROM \`$DB\`.sra_snapshots FINAL WHERE table_name = 'sra_runs'"
assert_query "sra_accessions: loaded within ten days" "
    SELECT max(source_modified) >= now() - INTERVAL 10 DAY FROM \`$DB\`.sra_snapshots FINAL WHERE table_name = 'sra_accessions'"

assert_unique sra_runs acc
# Not unique in the source: SRA_Accessions.tab lists 11 of its 165 M accessions twice (2026-11-26),
# e.g. a sample under two submissions, or a suppressed run on two lines. Kept as published.
assert_query "sra_accessions: accessions repeat only where the source repeats them" "
    SELECT count() - uniqExact(accession) < 1000 FROM \`$DB\`.sra_accessions"

# Run accessions come from the three INSDC partners and nothing else.
assert_query "run accessions are SRR, ERR or DRR" "
    SELECT countIf(NOT match(acc, '^(SRR|ERR|DRR)[0-9]+\$')) = 0 FROM \`$DB\`.sra_runs"
assert_query "accession types are the six SRA object types" "
    SELECT countIf(type NOT IN ('SUBMISSION', 'STUDY', 'SAMPLE', 'EXPERIMENT', 'RUN', 'ANALYSIS')) = 0
    FROM \`$DB\`.sra_accessions"
# The accession list is read positionally. Columns shifted by one would put dates in `status`
# and types in `received`; these catch that.
assert_query "statuses are the four SRA statuses" "
    SELECT countIf(status NOT IN ('live', 'suppressed', 'unpublished', 'withdrawn')) = 0
    FROM \`$DB\`.sra_accessions"
assert_query "receipt dates were parsed" "
    SELECT countIf(received IS NULL) / count() < 0.001 FROM \`$DB\`.sra_accessions"

# The two tables describe the same archive: nearly every public run in sra_runs is a live,
# public RUN in sra_accessions. Checked on one study prefix range to keep it cheap.
assert_query "public runs are live runs in the accession list" "
    SELECT countIf(a.accession = '') / count() < 0.01
    FROM (SELECT acc FROM \`$DB\`.sra_runs WHERE acc LIKE 'SRR1234%') AS r
    LEFT JOIN (SELECT accession FROM \`$DB\`.sra_accessions WHERE type = 'RUN' AND accession LIKE 'SRR1234%') AS a
        ON a.accession = r.acc"

# Columns that must be populated if the Parquet schema still has them under these names.
assert_query "organisms were read" "
    SELECT countIf(organism = '') / count() < 0.01 FROM \`$DB\`.sra_runs"
assert_query "BioSample attributes were read" "
    SELECT countIf(length(attributes) = 0) / count() < 0.05 FROM \`$DB\`.sra_runs"
assert_query "run sizes were read" "
    SELECT countIf(mbases IS NULL) / count() < 0.05 FROM \`$DB\`.sra_runs"
# The first DDBJ run is the oldest object in the archive and must never disappear.
assert_query "DRR000001 is here" "
    SELECT count() = 1 FROM \`$DB\`.sra_accessions WHERE type = 'RUN' AND accession = 'DRR000001'"

monitor_finish
