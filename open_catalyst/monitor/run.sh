#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

sources="$(oc_archives | awk -v q="'" '{printf "%s%s%s%s", (NR > 1 ? "," : ""), q, $2, q}')"
nsrc="$(oc_archives | grep -c .)"
assert_query "all $nsrc archives are recorded as loaded" "
    SELECT count() = $nsrc FROM (SELECT DISTINCT source FROM \`$DB\`.open_catalyst_archives FINAL WHERE source IN ($sources))"
assert_query "the archive record agrees with the table" "
    SELECT countIf(a.frames != t.n OR a.members != t.m) = 0
    FROM \`$DB\`.open_catalyst_archives AS a FINAL
    LEFT JOIN (SELECT source, count() AS n, uniqExact(member) AS m FROM \`$DB\`.open_catalyst_frames GROUP BY source) AS t
        USING (source)"
# The S2EF READMEs state their frame counts; the docs' changelog gives the same numbers
# (train 133,934,018; val_id 999,866; val_ood_ads 999,838; val_ood_cat 999,809; val_ood_both 999,944).
assert_query "every archive whose README states a frame count has exactly that many" "
    SELECT countIf(toUInt64OrZero(extract(readme, 'total of (\\\\d+) (?:structures|frames)')) NOT IN (0, frames)) = 0
    FROM \`$DB\`.open_catalyst_archives FINAL"
assert_query "the S2EF validation sets have the documented frame counts" "
    SELECT groupArray((source, n)) = [('s2ef_val_id', 999866), ('s2ef_val_ood_ads', 999838), ('s2ef_val_ood_both', 999944), ('s2ef_val_ood_cat', 999809)]
    FROM (SELECT source, count() AS n FROM \`$DB\`.open_catalyst_frames
          WHERE project = 'OC20' AND source LIKE 's2ef_val_%' GROUP BY source ORDER BY source)"
assert_query "S2EF train has the documented 133,934,018 frames" "
    SELECT count() = 133934018 FROM \`$DB\`.open_catalyst_frames WHERE project = 'OC20' AND source = 's2ef_train_all'"
assert_query "no frame of a source is loaded twice" "
    SELECT count() = uniqExact(cityHash64(source, member, member_index)) FROM \`$DB\`.open_catalyst_frames"
assert_query "every frame has one position and one force per atom and a 3x3 cell" "
    SELECT countIf(length(positions) != natoms OR length(forces) != natoms OR length(cell) != 3 OR natoms = 0) = 0
    FROM \`$DB\`.open_catalyst_frames"
assert_query "OC20 S2EF frames all carry a reference energy, and nothing else does" "
    SELECT countIf((reference_energy IS NOT NULL) != (project = 'OC20' AND startsWith(source, 's2ef_'))) = 0
    FROM \`$DB\`.open_catalyst_frames"
assert_query "ODAC23 frames all carry the raw total energy" "
    SELECT countIf(total_energy IS NULL) = 0 FROM \`$DB\`.open_catalyst_frames WHERE project = 'ODAC23'"
# Where an S2EF frame and an IS2RE trajectory frame are the same calculation, they must agree.
assert_query "S2EF val_id frames match the val_id trajectories where both have them" "
    SELECT countIf(s.energy != t.energy OR s.forces != t.forces) = 0
    FROM (SELECT system_id, frame, energy, forces FROM \`$DB\`.open_catalyst_frames
          WHERE project = 'OC20' AND source = 's2ef_val_id' AND system_id IN (
              SELECT system_id FROM \`$DB\`.open_catalyst_frames
              WHERE project = 'OC20' AND source = 'is2res_val_id_trajectories' AND frame = 0 LIMIT 200)) AS s
    INNER JOIN (SELECT system_id, frame, energy, forces FROM \`$DB\`.open_catalyst_frames
                WHERE project = 'OC20' AND source = 'is2res_val_id_trajectories') AS t USING (system_id, frame)"
assert_query "open_catalyst_systems has every OC20 and OC22 system of the mapping files" "
    SELECT countIf(project = 'OC20') = 1281041 AND countIf(project = 'OC22') = 62331 FROM \`$DB\`.open_catalyst_systems"
assert_query "OC20 S2EF reference energies agree with the mapping's" "
    SELECT countIf(f.reference_energy != s.reference_energy) = 0
    FROM (SELECT system_id, any(reference_energy) AS reference_energy FROM \`$DB\`.open_catalyst_frames
          WHERE project = 'OC20' AND source = 's2ef_val_id' GROUP BY system_id) AS f
    INNER JOIN \`$DB\`.open_catalyst_systems AS s ON s.project = 'OC20' AND s.system_id = f.system_id"
assert_query "open_catalyst_oc22_splits has OC22's six split lists, every entry a loaded trajectory" "
    SELECT count() = 106660 AND uniqExact(task, split) = 6
       AND countIf(member NOT IN (SELECT DISTINCT member FROM \`$DB\`.open_catalyst_frames WHERE source = 'oc22_trajectories')) = 0
    FROM \`$DB\`.open_catalyst_oc22_splits"
monitor_finish
