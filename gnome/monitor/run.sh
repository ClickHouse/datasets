#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# The December 2024 bucket: 554,054 materials, 139,541 r2SCAN rows, 54,485 + 31,844 hull references.
assert_min_rows gnome "${GNOME_MIN_ROWS:-550000}"
assert_min_rows gnome_r2scan "${GNOME_MIN_R2SCAN:-139000}"
assert_min_rows gnome_hull_references "${GNOME_MIN_HULL:-86000}"
assert_min_rows gnome_files 5

# The ledger against the tables: the ledger's numbers were counted from the source files at load time.
assert_query "gnome holds as many materials as the summary CSV had" "
    SELECT (SELECT count() FROM \`$DB\`.gnome) = (SELECT rows FROM \`$DB\`.gnome_files WHERE object = 'gnome_data/stable_materials_summary.csv')"
assert_query "gnome holds as many materials as by_id.zip had CIFs" "
    SELECT (SELECT count() FROM \`$DB\`.gnome) = (SELECT rows FROM \`$DB\`.gnome_files WHERE object = 'gnome_data/by_id.zip')"
assert_query "gnome_r2scan matches its ledger row" "
    SELECT (SELECT count() FROM \`$DB\`.gnome_r2scan) = (SELECT rows FROM \`$DB\`.gnome_files WHERE target = 'gnome_r2scan')"
assert_query "gnome_hull_references matches its ledger rows" "
    SELECT (SELECT count() FROM \`$DB\`.gnome_hull_references) = (SELECT sum(rows) FROM \`$DB\`.gnome_files WHERE target = 'gnome_hull_references')"
assert_unique gnome material_id
assert_unique gnome_r2scan material_id
# Not all of them: the r2SCAN file dates from 2023 and 22,498 of its 139,541 materials (16%) are no
# longer in the December 2024 summary. More than a fifth missing would mean a broken join key.
assert_query "most r2SCAN rows are current GNoME materials" "
    SELECT countIf(material_id NOT IN (SELECT material_id FROM \`$DB\`.gnome)) < 0.2 * count() FROM \`$DB\`.gnome_r2scan"
assert_query "every structure has nsites sites and a 3x3 lattice" "
    SELECT countIf(length(species) != nsites OR length(positions) != nsites OR length(lattice) != 3 OR cif = '') = 0
    FROM \`$DB\`.gnome"
assert_query "the lattice rebuilt from the CIF has the summary's volume" "
    SELECT countIf(abs(abs(
        lattice[1][1] * (lattice[2][2] * lattice[3][3] - lattice[2][3] * lattice[3][2])
      - lattice[1][2] * (lattice[2][1] * lattice[3][3] - lattice[2][3] * lattice[3][1])
      + lattice[1][3] * (lattice[2][1] * lattice[3][2] - lattice[2][2] * lattice[3][1])) - volume) > 0.01 * volume) = 0
    FROM \`$DB\`.gnome"
assert_query "space groups are 1-230 and hull distances non-negative" "
    SELECT min(spacegroup) >= 1 AND max(spacegroup) <= 230 AND min(e_above_hull) >= 0 FROM \`$DB\`.gnome"
assert_query "a band gap for most materials (72% when written)" "
    SELECT countIf(band_gap IS NOT NULL) > 0.6 * count() FROM \`$DB\`.gnome"
# The first row of stable_materials_summary.csv.
assert_query "000006a8c4 is Cs(ZrS2)3 in C2/m with 10 sites" "
    SELECT count() = 1 AND any(formula) = 'Cs(ZrS2)3' AND any(spacegroup) = 12 AND any(nsites) = 10
           AND any(species) = ['Cs','Zr','Zr','Zr','S','S','S','S','S','S']
    FROM \`$DB\`.gnome WHERE material_id = '000006a8c4'"
monitor_finish
