#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# v1.8 (February 2026): 1,407,395 standard formation energies, 1,407,285 entries, 88.9 M atoms.
assert_min_rows oqmd "${OQMD_MIN_ROWS:-1300000}"
assert_min_rows oqmd_entries "${OQMD_MIN_ENTRIES:-1300000}"
assert_min_rows oqmd_atoms "${OQMD_MIN_ATOMS:-80000000}"
assert_min_rows oqmd_spacegroups 230

# Every table against the ledger: the ledger holds what the dump gave at load time.
for t in oqmd oqmd_entries oqmd_calculations oqmd_formation_energies oqmd_structures oqmd_atoms \
         oqmd_compositions oqmd_spacegroups oqmd_elements oqmd_prototypes oqmd_expt_formation_energies \
         oqmd_reference_energies oqmd_hubbards oqmd_publications oqmd_journals oqmd_meta_data \
         oqmd_entries_meta_data; do
    assert_query "$t matches its ledger row" "
        SELECT (SELECT count() FROM \`$DB\`.\`$t\`) = (SELECT any(rows) FROM \`$DB\`.oqmd_loads WHERE table = '$t')"
done
assert_query "one release in the ledger" "SELECT uniqExact(release) = 1 FROM \`$DB\`.oqmd_loads"
assert_unique oqmd "entry_id, calculation_id"
assert_unique oqmd_entries id
assert_unique oqmd_atoms id
# The oqmd table against the raw ones it was built from.
assert_query "oqmd has one row per standard formation energy" "
    SELECT (SELECT count() FROM \`$DB\`.oqmd) = (SELECT count() FROM \`$DB\`.oqmd_formation_energies WHERE fit_id = 'standard')"
assert_query "all but a handful of materials have a structure with atoms" "
    SELECT countIf(length(species) = 0) < 100 FROM \`$DB\`.oqmd"
assert_query "site arrays are the length of nsites" "
    SELECT countIf(length(species) > 0 AND (length(species) != nsites OR length(positions) != nsites)) = 0 FROM \`$DB\`.oqmd"
assert_query "space groups are 0-230 and almost always known" "
    SELECT max(spacegroup) <= 230 AND countIf(spacegroup = 0) < 0.01 * count() FROM \`$DB\`.oqmd"
assert_query "e_above_hull is the non-negative part of stability" "
    SELECT countIf(e_above_hull != greatest(stability, 0) OR e_above_hull < 0) = 0 FROM \`$DB\`.oqmd"
assert_query "some 7% of materials are on the hull" "
    SELECT countIf(stability <= 0) BETWEEN 0.03 * count() AND 0.15 * count() FROM \`$DB\`.oqmd"
# Rock salt NaCl, entry 3735 (ICSD 18189): Fm-3m, formation energy -2.05 eV/atom against OQMD's fitted
# elemental references, within a meV/atom of the hull.
assert_query "entry 3735 is rock-salt NaCl at -2.05 eV/atom, on or next to the hull" "
    SELECT count() = 1 AND any(composition) = 'Cl1 Na1' AND any(spacegroup) = 225
           AND any(formation_energy) BETWEEN -2.1 AND -2.0 AND any(e_above_hull) < 0.005 AND NOT any(is_duplicate)
    FROM \`$DB\`.oqmd WHERE entry_id = 3735"
monitor_finish
