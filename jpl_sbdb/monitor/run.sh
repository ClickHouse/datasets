#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows jpl_sbdb_bodies 1500000
assert_fresh jpl_sbdb_bodies retrieved_at '14 DAY'
assert_query "Ceres is body 1 and is still an asteroid" "
    SELECT count() = 1 FROM \`$DB\`.jpl_sbdb_bodies WHERE pdes = '1' AND full_name LIKE '1 Ceres%' AND kind = 'an'"
assert_query "every hazardous object is also near-Earth" "
    SELECT countIf(pha AND NOT neo) = 0 FROM \`$DB\`.jpl_sbdb_bodies"
assert_query "eccentricity is not negative" "
    SELECT min(e) >= 0 FROM \`$DB\`.jpl_sbdb_bodies"
# q = a(1-e) is the definition, so this is a check that a, e and q were read into the right columns
# rather than shifted by one - the failure a column-oriented API makes easy.
assert_query "perihelion agrees with the semi-major axis and eccentricity" "
    SELECT countIf(abs(q - a * (1 - e)) > 0.01) / count() < 0.001
    FROM \`$DB\`.jpl_sbdb_bodies WHERE e < 1 AND a > 0"
assert_query "inclinations are degrees" "
    SELECT min(i) >= 0 AND max(i) <= 180 FROM \`$DB\`.jpl_sbdb_bodies"
# 1I/'Oumuamua, 2I/Borisov and 3I/ATLAS, by the only thing that actually distinguishes them: an
# orbit far too hyperbolic to have been perturbed into. SBDB has no 'I' prefix and files them under
# two different classes - HYA for 'Oumuamua, HYP for the comets - so eccentricity is the test. The
# 490-odd bodies at e just above 1.00 are Oort-cloud comets nudged onto marginal escapes.
assert_query "the interstellar objects are here" "
    SELECT count() >= 3 FROM \`$DB\`.jpl_sbdb_bodies WHERE e > 1.15"
assert_query "most bodies are main-belt asteroids" "
    SELECT countIf(class = 'MBA') / count() > 0.5 FROM \`$DB\`.jpl_sbdb_bodies"
assert_query "diameters are missing rather than zero" "
    SELECT countIf(diameter = 0) = 0 FROM \`$DB\`.jpl_sbdb_bodies"
monitor_finish
