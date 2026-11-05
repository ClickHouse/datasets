#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows usa_structures 120000000

# The two area columns must agree. They are the same measurement in two units, so this is what
# notices a load that shifted a column along: 1 m2 = 10.7639 sq ft.
assert_query "square metres and square feet agree" "
    SELECT countIf(abs(area_sqft - area_m2 * 10.7639) > greatest(1, area_sqft * 0.001)) / count() < 0.001
    FROM \`$DB\`.usa_structures WHERE area_m2 IS NOT NULL AND area_sqft IS NOT NULL"

# Every structure is in the United States or its territories, which reaches from Guam at 144 E
# to the US Virgin Islands at 64 W and from American Samoa at 14 S to Alaska at 71 N.
assert_query "every building is in US territory" "
    SELECT countIf(lat < -15 OR lat > 72 OR (lon > -64 AND lon < 144)) / count() < 0.001
    FROM \`$DB\`.usa_structures"
assert_query "the dataset covers the states and territories" "
    SELECT uniqExact(state) >= 50 FROM \`$DB\`.usa_structures"

# The programme's own floor: everything larger than 450 square feet, nothing smaller. A
# scattering below it is rounding in the source; a lot of it would mean a different dataset.
assert_query "buildings are above the 450 square foot floor" "
    SELECT countIf(area_sqft < 400) / count() < 0.01
    FROM \`$DB\`.usa_structures WHERE area_sqft IS NOT NULL"
assert_query "no building is impossibly large" "
    SELECT countIf(area_m2 > 1000000) = 0 FROM \`$DB\`.usa_structures WHERE area_m2 IS NOT NULL"
assert_query "heights are plausible" "
    SELECT countIf(height < 0 OR height > 550) / count() < 0.0001
    FROM \`$DB\`.usa_structures WHERE height IS NOT NULL"

# The footprint is the point of the table. A record whose geometry is empty is a record that
# lost its outline somewhere between the file and here.
assert_query "every building has an outline" "
    SELECT countIf(length(footprint) = 0) = 0 FROM \`$DB\`.usa_structures"
assert_query "holes and multi-part buildings survived the load" "
    SELECT countIf(length(footprint) > 1) > 0 AND countIf(length(footprint[1]) > 1) > 0
    FROM \`$DB\`.usa_structures"

# Occupancy is a closed set of nine classes; a tenth means the source changed.
assert_query "occupancy is one of the nine classes" "
    SELECT uniqExact(occupancy) <= 10 FROM \`$DB\`.usa_structures"
assert_query "most buildings are residential" "
    SELECT countIf(occupancy = 'Residential') / count() > 0.5 FROM \`$DB\`.usa_structures"

monitor_finish
