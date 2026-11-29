#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# Releases loaded 2026-11-29: dft_3d 93,902 (2025-09-24) + dft_2d 1,103, jff 2,538, supercon 1,058 +
# 161, vacancydb 464, surfacedb 607, interfacedb 593, qe_tb 829,576.
assert_min_rows jarvis_dft 90000
assert_min_rows jarvis_ff 2500
assert_min_rows jarvis_supercon 1200
assert_min_rows jarvis_vacancies 450
assert_min_rows jarvis_surfaces 600
assert_min_rows jarvis_interfaces 580
assert_min_rows jarvis_qe_tb 800000
assert_unique jarvis_dft "dataset, jid"
assert_unique jarvis_ff jid
assert_unique jarvis_supercon "dataset, jid"
assert_unique jarvis_vacancies id
assert_unique jarvis_surfaces name
assert_unique jarvis_interfaces "name, record_index"
assert_unique jarvis_qe_tb jid

# Against the source's own count: each table holds exactly the records of the files in its ledger.
for t in jarvis_dft jarvis_ff jarvis_supercon jarvis_vacancies jarvis_surfaces jarvis_interfaces jarvis_qe_tb; do
    assert_query "$t holds the records of the files last loaded into it" "
        SELECT (SELECT count() FROM \`$DB\`.$t) =
               (SELECT sum(r) FROM (SELECT dataset, argMax(rows, loaded_at) AS r FROM \`$DB\`.jarvis_releases
                                    WHERE table_name = '$t' GROUP BY dataset))"
done

assert_query "both DFT datasets are present" "
    SELECT arraySort(groupUniqArray(dataset)) = ['dft_2d', 'dft_3d'] FROM \`$DB\`.jarvis_dft"
# The trap this guards: invalid JSON (bare NaN) made JSONExtract return defaults - 179 dft_3d rows
# with no jid, formula or structure.
assert_query "every DFT record parsed: id, formula, structure" "
    SELECT countIf(jid = '' OR formula = '' OR length(lattice_mat) != 3 OR length(site_elements) = 0 OR spg_number = 0) = 0
    FROM \`$DB\`.jarvis_dft"
assert_query "every DFT record has an OptB88vdW band gap" "
    SELECT countIf(optb88vdw_bandgap IS NULL) = 0 FROM \`$DB\`.jarvis_dft"
assert_query "every QE-TB record parsed, including the NaN and InF formulas" "
    SELECT countIf(jid = '' OR formula = '' OR length(forces) != natoms) = 0
       AND countIf(formula = 'NaN') > 0 AND countIf(formula = 'InF') > 0
    FROM \`$DB\`.jarvis_qe_tb"
# JVASP-1002 is silicon: OptB88vdW gap 0.73 eV, TBmBJ 1.28 eV (experiment 1.12).
assert_query "JVASP-1002 is silicon with its two band gaps" "
    SELECT any(formula) = 'Si' AND any(spg_number) = 227
       AND abs(any(optb88vdw_bandgap) - 0.73) < 0.05 AND abs(any(mbj_bandgap) - 1.28) < 0.05
    FROM \`$DB\`.jarvis_dft WHERE jid = 'JVASP-1002'"
assert_query "TBmBJ gaps are larger than OptB88vdW gaps on average" "
    SELECT avg(mbj_bandgap - optb88vdw_bandgap) > 0.3 FROM \`$DB\`.jarvis_dft WHERE mbj_bandgap IS NOT NULL"
assert_query "superconducting Tc values are physical" "
    SELECT min(tc) >= 0 AND max(tc) < 100 FROM \`$DB\`.jarvis_supercon"
# 2026-11-29: every vacancy, surface and interface host is in jarvis_dft; 7 of the 1,219 supercon
# materials are not (their jids are absent from the dft_3d and dft_2d releases).
assert_query "the defect, surface and interface hosts are JARVIS-DFT materials" "
    SELECT (SELECT countIf(jid NOT IN (SELECT jid FROM \`$DB\`.jarvis_dft)) FROM \`$DB\`.jarvis_vacancies)
         + (SELECT countIf(jid NOT IN (SELECT jid FROM \`$DB\`.jarvis_dft)) FROM \`$DB\`.jarvis_surfaces)
         + (SELECT countIf(film_jid NOT IN (SELECT jid FROM \`$DB\`.jarvis_dft)) FROM \`$DB\`.jarvis_interfaces) = 0"
assert_query "nearly every supercon material is a JARVIS-DFT material" "
    SELECT countIf(jid NOT IN (SELECT jid FROM \`$DB\`.jarvis_dft)) <= 20 FROM \`$DB\`.jarvis_supercon"
monitor_finish
