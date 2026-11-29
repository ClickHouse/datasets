#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

A="\`$DB\`.earthchem_analyses"
V="\`$DB\`.earthchem_values"
L="\`$DB\`.earthchem_loads"

# Sizes measured on 2026-11-29: ~756,000 analyses and ~7.3 million values (256 shards of about
# 2,950 and 29,000). The bounds catch a table that is a fraction of that.
assert_min_rows earthchem_analyses 700000
assert_min_rows earthchem_values 6500000

# The reconciliation: each table holds exactly what the last load's ledger says the crawl read.
assert_query "earthchem_analyses holds what the last load read" "
    SELECT (SELECT count() FROM $A) = (SELECT analyses FROM $L ORDER BY loaded_at DESC LIMIT 1)"
assert_query "earthchem_values holds what the last load read" "
    SELECT (SELECT count() FROM $V) = (SELECT value_rows FROM $L ORDER BY loaded_at DESC LIMIT 1)"
# And the two tables agree with each other: every analysis's value_count adds up to the values
# table, and no value points at an analysis that is not there.
assert_query "the analyses' value counts add up to earthchem_values" "
    SELECT (SELECT sum(value_count) FROM $A) = (SELECT count() FROM $V)"
assert_query "every value belongs to an analysis in earthchem_analyses" "
    SELECT count() = 0 FROM $V WHERE batch_id NOT IN (SELECT batch_id FROM $A)"
assert_unique earthchem_analyses batch_id

# Against the source. Its count is an estimate that wobbles by a few percent (see
# earthchem_loads.sql), so this is a band, not an equality; a shard lost or a source that has
# grown by a tenth since the last reload falls outside it.
src="$(earthchem_fetch count 2>/dev/null || echo 0)"
assert_query "the table is within 5% of the API's count of analyses ($src)" "
    SELECT $src > 0 AND abs((SELECT count() FROM $A) - $src) <= $src * 0.05"

assert_query "a load completed within the last 40 days" "
    SELECT max(loaded_at) >= now() - INTERVAL 40 DAY FROM $L"

# Shape. PetDB is mostly PetDB (96% on 2026-11-29); nearly every sample has a position; and a
# whole-rock SiO2 in wt% is a number between 0 and 100 - a parse that shifted columns would not be.
assert_query "data_source is PetDB for most analyses" "
    SELECT countIf(data_source = 'PetDB') / count() > 0.85 FROM $A"
assert_query "most analyses have coordinates" "
    SELECT countIf(latitude IS NOT NULL) / count() > 0.9 FROM $A"
assert_query "whole-rock SiO2 in wt% lies between 0 and 100" "
    SELECT countIf(value BETWEEN 0 AND 100) / count() > 0.999
    FROM $V WHERE variable = 'SiO2' AND unit = 'wt%' AND analyzed_material = 'WHOLE ROCK'"
assert_query "major, trace and isotope groups are all present" "
    SELECT countIf(variable_group = 'MAJ') > 1000000 AND countIf(variable_group = 'TE') > 500000
       AND countIf(variable_group = 'IR') > 50000 FROM $V"
monitor_finish
