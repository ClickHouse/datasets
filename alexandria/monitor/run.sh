#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# The 2025.07.02 PBE release plus the 2D, 1D, PBEsol and SCAN sets: ALEX_MIN_ROWS entries in 71
# files when this was written (the exact figure is in the README).
assert_min_rows alexandria "${ALEX_MIN_ROWS:-6000000}"
assert_min_rows alexandria_files "${ALEX_MIN_FILES:-71}"

# The ledger against the table, measured independently: the ledger's numbers come from query_log
# at insert time, the table is counted now. A duplicated or half-loaded file shows up here.
assert_query "every file's rows match its ledger entry" "
    SELECT count() = 0 FROM (
        SELECT file, entries, n
        FROM \`$DB\`.alexandria_files AS f
        LEFT JOIN (SELECT file, count() AS n FROM \`$DB\`.alexandria GROUP BY file) AS t USING (file)
        WHERE entries != n)"
assert_query "no rows from a file the ledger does not list" "
    SELECT count() = 0 FROM \`$DB\`.alexandria
    WHERE file NOT IN (SELECT file FROM \`$DB\`.alexandria_files)"
# Empty ids are source defects kept as rows (one in pbe_2d/alexandria_2d_000, 2026-12); a few at most.
assert_query "material_id is unique per functional, apart from a handful of empty ids" "
    SELECT max(c) = 1 AND (SELECT countIf(material_id = '') FROM \`$DB\`.alexandria) < 10
    FROM (SELECT count() AS c FROM \`$DB\`.alexandria WHERE material_id != '' GROUP BY functional, material_id
          SETTINGS max_bytes_before_external_group_by = 3000000000)"
assert_query "all five sets are present (PBE 3D/2D/1D, PBEsol, SCAN)" "
    SELECT uniqExact(functional, dimensionality) = 5 FROM \`$DB\`.alexandria"
assert_query "species, positions, forces and magmoms all have nsites entries" "
    SELECT countIf(length(species) != nsites OR length(positions) != nsites
                   OR length(forces) != nsites OR length(magmoms) != nsites) = 0
    FROM \`$DB\`.alexandria"
assert_query "every lattice is 3x3 and every cell has a positive volume" "
    SELECT countIf(length(lattice) != 3 OR arrayExists(v -> length(v) != 3, lattice) OR volume <= 0) = 0
    FROM \`$DB\`.alexandria"
assert_query "space groups are 1-230" "
    SELECT min(spacegroup) >= 1 AND max(spacegroup) <= 230 FROM \`$DB\`.alexandria"
# Hull distances are non-negative by construction; a negative one means a column got shifted.
assert_query "e_above_hull is never meaningfully negative" "
    SELECT min(e_above_hull) > -0.001 FROM \`$DB\`.alexandria"
# PBEsol and SCAN recompute PBE crystals under the same ids. They were computed from an older PBE
# release: 6,446 of their 415,419 ids (1.55%, the same ids in both) are not in PBE 2025.07.02.
assert_query "PBEsol and SCAN ids are (almost all) PBE 3D ids" "
    SELECT countIf(material_id NOT IN (SELECT material_id FROM \`$DB\`.alexandria WHERE functional = 'PBE' AND dimensionality = 3))
           < 0.025 * count()
    FROM \`$DB\`.alexandria WHERE functional IN ('PBEsol', 'SCAN')"
# Diamond-structure silicon, agm003157600 (looked up through the site's OPTIMADE API): space group
# 227, with the well-known PBE underestimate of the 1.1 eV experimental gap - PBE gives 0.65 eV.
assert_query "agm003157600 is diamond silicon with a PBE gap of 0.6-0.7 eV" "
    SELECT count() = 1 AND any(formula) = 'Si' AND any(spacegroup) = 227 AND any(band_gap) BETWEEN 0.6 AND 0.7
    FROM \`$DB\`.alexandria
    WHERE functional = 'PBE' AND material_id = 'agm003157600'"
monitor_finish
