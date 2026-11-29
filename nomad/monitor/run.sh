#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

T="\`$DB\`.nomad_entries"

# Against the source's own count. The table is rebuilt monthly and NOMAD grows by a few hundred
# thousand entries a month (more when a database such as Alexandria is mirrored in one go), so the
# table may trail the API; it must not be a fraction of it, and it cannot exceed it by much
# unless NOMAD deleted a lot.
api_total="$(nomad_api_total 2>/dev/null || true)"
if [ -n "$api_total" ]; then
    assert_query "nomad_entries holds 90-102% of the $api_total public entries the API counts" "
        SELECT count() BETWEEN 0.90 * $api_total AND 1.02 * $api_total FROM $T"
else
    monitor_fail "could not read the entry count from $NOMAD_API"
fi
# 19,425,997 on 2026-11-29.
assert_min_rows nomad_entries 18000000
assert_unique nomad_entries entry_id
assert_query "every entry has an upload, a parser and a creation time" "
    SELECT countIf(upload_id = '' OR parser_name = '' OR entry_create_time IS NULL) = 0 FROM $T"
# The rebuild is monthly; the newest entry is from shortly before the last one.
assert_query "the newest entry is less than 62 days old" "
    SELECT max(entry_create_time) >= now() - INTERVAL 62 DAY FROM $T"
# The big mirrored databases are all there (counts on 2026-11-29: AFLOW 6.79 M, Alexandria under
# Miguel Marques 5.96 M, OQMD 623 k, Materials Project ~59 k). A shard lost or a filter wrong
# shows as one of them collapsing.
assert_query "AFLOW, OQMD and the Materials Project are all present in size" "
    SELECT countIf(origin = 'AFLOW') > 6000000 AND countIf(origin = 'OQMD') > 500000
       AND countIf(origin = 'Materials Project') > 10000 FROM $T"
# Every shard of the id space is populated (64 first characters, ~300 k entries each).
assert_query "all 64 first characters of entry_id are present, none under 150 k" "
    SELECT count() = 64 AND min(c) > 150000
    FROM (SELECT substring(entry_id, 1, 1) AS s, count() AS c FROM $T GROUP BY s)"
# Units: lattice parameters are in angstrom (not metres) and gaps in eV (not joules). A quantile,
# not the max: NOMAD itself holds a few absurd gaps - ten `exciting` entries of one upload at 193
# to 385 eV on 2026-11-29 (WR9cheV6SXwQbS9e4kOZm6dSdtoY is one), against a 99.9th percentile of
# 7.6 eV. A wrong unit conversion would move the quantile by orders of magnitude.
assert_query "lattice parameters are in angstrom and band gaps in eV" "
    SELECT medianIf(a, a > 0) BETWEEN 2 AND 30
       AND quantileIf(0.999)(arrayMax(band_gaps), notEmpty(band_gaps)) BETWEEN 3 AND 30 FROM $T"
# An AFLOW ternary, published 2019-12-02: NbSrY2 in R3m (160).
assert_query "_-J7kbg-kpZPm4LY9bMGMWTt15qd is AFLOW's NbSrY2 in R3m" "
    SELECT count() = 1 AND any(formula_hill) = 'NbSrY2' AND any(space_group_number) = 160
       AND any(origin) = 'AFLOW' AND any(program_name) = 'VASP'
    FROM $T WHERE entry_id = '_-J7kbg-kpZPm4LY9bMGMWTt15qd'"
monitor_finish
