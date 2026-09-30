#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows gaia_source 10000000
assert_min_rows gaia_files 20
assert_query "coordinates are on the sphere" "
    SELECT min(ra) >= 0 AND max(ra) <= 360 AND min(dec) >= -90 AND max(dec) <= 90
    FROM \`$DB\`.gaia_source"
assert_query "galactic coordinates are too" "
    SELECT min(l) >= 0 AND max(l) <= 360 AND min(b) >= -90 AND max(b) <= 90
    FROM \`$DB\`.gaia_source"
# source_id's top bits are the HEALPix level 12 pixel, which is the whole reason the sort key works.
# If that ever stopped being true, ordering by source_id would stop being ordering by sky position.
assert_query "source_id still encodes the sky position" "
    SELECT count() = 0 FROM \`$DB\`.gaia_source
    WHERE intDiv(source_id, 8796093022208) NOT BETWEEN 0 AND 786431"
assert_query "every star is in a file we recorded" "
    SELECT count() = 0 FROM \`$DB\`.gaia_source
    WHERE intDiv(source_id, 8796093022208) NOT IN (
        SELECT arrayJoin(range(healpix8_min, healpix8_max + 1)) FROM \`$DB\`.gaia_files FINAL)"
assert_query "the ledger agrees with the table" "
    SELECT (SELECT sum(rows) FROM \`$DB\`.gaia_files FINAL) = (SELECT count() FROM \`$DB\`.gaia_source)"
# A missing parallax is null, never zero: zero would place the star at infinite distance, and a
# meaningful fraction of Gaia sources genuinely have no distance measurement at all.
assert_query "parallax is missing rather than zero" "
    SELECT countIf(parallax = 0) = 0 FROM \`$DB\`.gaia_source"
assert_query "some sources have no parallax, as expected" "
    SELECT countIf(parallax IS NULL) / count() BETWEEN 0.001 AND 0.5 FROM \`$DB\`.gaia_source"
assert_query "magnitudes are magnitudes" "
    SELECT min(phot_g_mean_mag) > 1 AND max(phot_g_mean_mag) < 25 FROM \`$DB\`.gaia_source"
assert_query "the brightest stars are where the plane is" "
    SELECT avg(abs(b)) < 40 FROM \`$DB\`.gaia_source WHERE phot_g_mean_mag < 12"
monitor_finish
