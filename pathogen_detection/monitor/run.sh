#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# ~3.0 M isolates in 2026-11 (BigQuery's isolates table: 3,011,692).
assert_min_rows pathogen_isolates 2500000
assert_query "the newest load's rows add up to the table" "
    SELECT (SELECT sum(source_rows) FROM \`$DB\`.pathogen_snapshots FINAL
            WHERE table_name = 'pathogen_isolates' AND loaded_at = (SELECT max(loaded_at) FROM \`$DB\`.pathogen_snapshots FINAL WHERE table_name = 'pathogen_isolates'))
         = (SELECT count() FROM \`$DB\`.pathogen_isolates)"
assert_query "loaded within a week" "
    SELECT max(loaded_at) >= now() - INTERVAL 7 DAY FROM \`$DB\`.pathogen_snapshots FINAL"
assert_query "the big groups are all here" "
    SELECT countIf(organism_group IN ('Salmonella', 'Escherichia_coli_Shigella', 'Campylobacter', 'Listeria', 'Klebsiella')) = 5
    FROM (SELECT DISTINCT organism_group FROM \`$DB\`.pathogen_isolates)"
assert_unique pathogen_isolates "organism_group, target_acc"
# Positional read: a shifted column would put dates where ids are. Isolate ids are PDT..., and
# AMRFinderPlus ran on nearly all of them.
assert_query "isolate ids are PDT accessions" "
    SELECT countIf(NOT startsWith(target_acc, 'PDT')) = 0 FROM \`$DB\`.pathogen_isolates"
assert_query "AMRFinderPlus results were read" "
    SELECT countIf(amrfinder_version != '') / count() > 0.95 FROM \`$DB\`.pathogen_isolates"
assert_query "gene counts match the genotype lists" "
    SELECT countIf(number_amr_genes != length(amr_genotypes)) / count() < 0.01 FROM \`$DB\`.pathogen_isolates WHERE organism_group = 'Listeria'"
assert_query "clustered isolates exist in the isolate table" "
    SELECT countIf(target_acc NOT IN (SELECT target_acc FROM \`$DB\`.pathogen_isolates WHERE organism_group = 'Listeria')) / count() < 0.01
    FROM \`$DB\`.pathogen_clusters WHERE organism_group = 'Listeria'"
monitor_finish
