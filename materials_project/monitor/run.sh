#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# Build 2026.09.28: 280,159 materials, 488,513 thermo docs, 13,283 elastic tensors, 6,847 insertion
# electrodes, 270,081 robocrys docs (269,081 materials). Floors leave room for deprecations.
assert_min_rows materials_project_summary 250000
assert_min_rows materials_project_thermo 430000
assert_min_rows materials_project_elasticity 12000
assert_min_rows materials_project_insertion_electrodes 6000
assert_min_rows materials_project_robocrys 240000
assert_unique materials_project_summary material_id
assert_unique materials_project_thermo "material_id, thermo_type"
assert_unique materials_project_elasticity material_id
assert_unique materials_project_insertion_electrodes "working_ion, id_charge, id_discharge"
assert_unique materials_project_robocrys material_id

# Against the source's own count: every table holds what its last ledger row says the Delta log had.
for pair in summary:materials_project_summary thermo:materials_project_thermo elasticity:materials_project_elasticity \
            insertion-electrodes:materials_project_insertion_electrodes robocrys:materials_project_robocrys; do
    c="${pair%%:*}"; t="${pair#*:}"
    assert_query "$t holds the rows the $c Delta log had, less duplicates" "
        SELECT (SELECT count() FROM \`$DB\`.$t) =
               (SELECT argMax(source_rows - duplicates, loaded_at) FROM \`$DB\`.materials_project_builds WHERE collection = '$c')"
done

assert_query "every material id is in the alphabetical form" "
    SELECT countIf(NOT match(material_id, '^mp-[a-z]{8}\$')) = 0 FROM \`$DB\`.materials_project_summary"
# mp-149 is silicon, mp-19017 LiFePO4 olivine (Pnma), mp-1143 alumina (corundum) - the decoding of
# the alphabetical ids is what makes these findable.
assert_query "mp-149 is diamond-cubic silicon" "
    SELECT count() = 1 AND any(formula_pretty) = 'Si' AND any(spacegroup_symbol) = 'Fd-3m'
    FROM \`$DB\`.materials_project_summary WHERE legacy_material_id = 'mp-149'"
assert_query "mp-19017 is olivine LiFePO4" "
    SELECT any(formula_pretty) = 'LiFePO4' AND any(spacegroup_number) = 62
    FROM \`$DB\`.materials_project_summary WHERE legacy_material_id = 'mp-19017'"
assert_query "every legacy id round-trips" "
    SELECT countIf(legacy_material_id != concat('mp-', toString(material_number))) = 0
    FROM \`$DB\`.materials_project_summary WHERE material_number <= 3347529"
assert_query "both licenses are present and nothing else" "
    SELECT arraySort(groupUniqArray(license)) = ['BY-C', 'BY-NC'] FROM \`$DB\`.materials_project_summary"
assert_query "the GNoME materials are the BY-NC ones" "
    SELECT countIf((batch_id = 'gnome_r2scan_statics') != (license = 'BY-NC')) = 0 FROM \`$DB\`.materials_project_summary"
assert_query "all three thermo schemes are present" "
    SELECT arraySort(groupUniqArray(thermo_type)) = ['GGA_GGA+U', 'GGA_GGA+U_R2SCAN', 'r2SCAN'] FROM \`$DB\`.materials_project_thermo"
assert_query "structures parse and agree with nsites" "
    SELECT countIf(length(site_species) != nsites OR JSONLength(structure, 'sites') != nsites) = 0
    FROM \`$DB\`.materials_project_summary"
assert_query "energies above hull are physical" "
    SELECT countIf(energy_above_hull < -1e-6) = 0 AND countIf(is_stable AND energy_above_hull > 1e-6) = 0
    FROM \`$DB\`.materials_project_summary"
assert_query "successful elastic tensors are 6x6" "
    SELECT countIf(length(elastic_tensor_ieee) != 6 OR arrayExists(r -> length(r) != 6, elastic_tensor_ieee)) = 0
    FROM \`$DB\`.materials_project_elasticity WHERE state = 'successful'"
assert_query "every robocrys material is a summary material" "
    SELECT countIf(material_id NOT IN (SELECT material_id FROM \`$DB\`.materials_project_summary)) = 0
    FROM \`$DB\`.materials_project_robocrys"
monitor_finish
