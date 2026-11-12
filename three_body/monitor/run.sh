#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# The six catalogues, with the counts their papers state. These are published totals, not
# something this loader chose, so an exact check is the right one.
assert_query "the six families have the counts their papers claim" \
    "SELECT groupArray((family, n)) = [('equal_mass_planar', 695), ('free_fall', 316),
                                       ('non_hierarchical', 135445), ('piano_trio', 273),
                                       ('three_d', 10059), ('unequal_mass_planar', 1349)]
     FROM (SELECT family, count() AS n FROM \`$DB\`.three_body_orbits FINAL
           GROUP BY family ORDER BY family)"
assert_query "148,137 orbits in total" \
    "SELECT count() = 148137 FROM \`$DB\`.three_body_orbits FINAL"

# Li & Liao report 13,315 of the 135,445 and 1,996 of the 10,059 as linearly stable.
assert_query "the stable orbits are the published 13,315 and 1,996" \
    "SELECT countIf(family = 'non_hierarchical') = 13315 AND countIf(family = 'three_d') = 1996
     FROM \`$DB\`.three_body_orbits FINAL WHERE stability = 'S'"

# The strongest check available, and it tests the part most likely to be wrong: whether each
# family's initial-condition convention was resolved correctly. T* = T|E|^(3/2) is published to
# four significant figures for the 2,360 orbits of the three older catalogues, and the energy
# here is computed from the resolved state. If a convention were misread - a sign, a factor of
# two in the third body's velocity - the energy would be wrong and this would not match.
assert_query "computed energy reproduces every published scaled period" \
    "SELECT max(abs(period * pow(abs(energy), 1.5) - scaled_period)) < 0.001
     FROM \`$DB\`.three_body_orbits FINAL WHERE scaled_period IS NOT NULL"

# Every family is constructed with zero total momentum, and the planar ones with zero angular
# momentum. Both are properties of the convention, so both are checks on the parse.
assert_query "total momentum is zero everywhere" \
    "SELECT max(greatest(abs(m1*vx1 + m2*vx2 + m3*vx3),
                         abs(m1*vy1 + m2*vy2 + m3*vy3),
                         abs(m1*vz1 + m2*vz2 + m3*vz3))) < 1e-9
     FROM \`$DB\`.three_body_orbits FINAL"
# Angular momentum is zero for some families and not others, and exactly which is a sharp
# consequence of each convention. Three families are searched in the zero-angular-momentum
# slice and say so in their papers. The non-hierarchical one is not: body 1 starts at (x1, 0)
# with its velocity along y, so Lz = m1*x1*v1 + m2*v2 and is generally nonzero. The two 3-D
# families have Lz = 0 by the symmetry of their initial state - bodies 1 and 2 mirror each
# other in z - but Lx and Ly are not. Checking which components vanish for which family is a
# much sharper test of the parse than "momentum is conserved".
assert_query "three families have no angular momentum at all" \
    "SELECT max(greatest(abs(lx), abs(ly), abs(lz))) = 0 FROM \`$DB\`.three_body_orbits FINAL
     WHERE family IN ('equal_mass_planar', 'unequal_mass_planar', 'free_fall')"
assert_query "the non-hierarchical family has Lz and nothing else" \
    "SELECT max(greatest(abs(lx), abs(ly))) = 0
         AND countIf(abs(lz) > 1e-12) > 100000 AND max(abs(lz)) < 1
     FROM \`$DB\`.three_body_orbits FINAL WHERE family = 'non_hierarchical'"
assert_query "the 3-D families have Lx and Ly but no Lz" \
    "SELECT max(abs(lz)) = 0 AND min(greatest(abs(lx), abs(ly))) > 0
     FROM \`$DB\`.three_body_orbits FINAL WHERE dimension = 3"

assert_query "every orbit is bound" \
    "SELECT max(energy) < 0 FROM \`$DB\`.three_body_orbits FINAL"

# The free group words and the topological sequences are joined on a key parsed out of HTML, so
# a change upstream would show up as a silent drop rather than an error.
assert_query "all 2,360 free group words are attached" \
    "SELECT count() = 2360 FROM \`$DB\`.three_body_orbits FINAL WHERE free_group_word != ''"
assert_query "all 10,059 topological sequences are attached" \
    "SELECT count() = 10059 FROM \`$DB\`.three_body_orbits FINAL WHERE topological_sequence != ''"
assert_query "the figure-eight is the figure-eight" \
    "SELECT free_group_word = 'BabA' AND round(period, 6) = 6.325914
     FROM \`$DB\`.three_body_orbits FINAL WHERE orbit = 'I.A-1' AND family = 'equal_mass_planar'"

# Trajectories: three bodies, 1,025 samples, every orbit.
assert_query "the trajectories are 148137 * 3 * 1025 points" \
    "SELECT count() = 455521275 FROM \`$DB\`.three_body_trajectories"
assert_query "step 0 is the published initial condition, to the last bit" \
    "SELECT max(greatest(abs(t.x - o.x1), abs(t.y - o.y1), abs(t.z - o.z1))) = 0
     FROM \`$DB\`.three_body_trajectories AS t
     INNER JOIN \`$DB\`.three_body_orbits AS o ON o.orbit_id = t.orbit_id
     WHERE t.step = 0 AND t.body = 1"

# The integration is only worth keeping if most of it closed. These bounds are the measured
# distribution with room to spare, not a target: 94% of orbits drift less than 1e-9 and 98%
# return to within 1e-6, and the rest are the long-period unstable ones whose published initial
# conditions have ten digits where they would need twenty.
assert_query "nine orbits in ten conserve energy to 1e-9 over the period" \
    "SELECT countIf(energy_drift < 1e-9) / count() > 0.9 FROM \`$DB\`.three_body_orbits FINAL"
assert_query "nine orbits in ten return to within 1e-6" \
    "SELECT countIf(return_error < 1e-6) / count() > 0.9 FROM \`$DB\`.three_body_orbits FINAL"

# Pictures: two per orbit for the three catalogues that published any.
assert_query "4,720 pictures, two for each of the 2,360 orbits that have them" \
    "SELECT count() = 4720 AND uniqExact(orbit_id) = 2360
     FROM \`$DB\`.three_body_pictures FINAL"
assert_query "every picture is a PNG" \
    "SELECT countIf(substring(image, 1, 4) != '\x89PNG') = 0 FROM \`$DB\`.three_body_pictures FINAL"

assert_query "the ledger names a revision for all six families" \
    "SELECT count() = 6 FROM \`$DB\`.three_body_files FINAL WHERE length(revision) = 40"

monitor_finish
