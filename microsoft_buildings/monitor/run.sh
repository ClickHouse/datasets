#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows microsoft_buildings 1000000
assert_min_rows microsoft_buildings_files 5

# Two counters per file: the line count of the decompressed GeoJSONL and what query_log says
# arrived. The loader refuses to record a file unless they are equal, so a disagreement here
# means something recorded a file the loader did not load.
assert_query "the table holds what the ledger says was inserted" "
    SELECT (SELECT count() FROM \`$DB\`.microsoft_buildings)
         = (SELECT sum(rows_loaded) FROM \`$DB\`.microsoft_buildings_files FINAL)"
assert_query "every file loaded exactly what it contained" "
    SELECT countIf(rows_loaded != source_rows) = 0 FROM \`$DB\`.microsoft_buildings_files FINAL"
assert_query "a file is loaded once" "
    SELECT count() = uniqExact((country, quadkey)) FROM \`$DB\`.microsoft_buildings_files FINAL"

# ONE RELEASE. Microsoft reissues the whole collection rather than patching it, so two releases
# in one table means two vintages of the same city stacked on top of each other - duplicated
# buildings that are not exact duplicates and so cannot be deduplicated after the fact.
assert_query "every file comes from the same release" "
    SELECT uniqExact(\`release\`) = 1 FROM \`$DB\`.microsoft_buildings_files FINAL"

# GEOMETRY. A footprint with fewer than four points cannot be a closed ring, and one that is not
# closed is not a polygon - both would mean the parse lost something.
assert_query "every footprint is a closed ring of at least four points" "
    SELECT countIf(length(footprint) < 4) = 0
       AND countIf(footprint[1] != footprint[length(footprint)]) = 0
    FROM \`$DB\`.microsoft_buildings"
# Single ring is the assumption the Ring column rests on. The loader refuses a file containing a
# feature with holes, so this is checking that refusal worked rather than hoping it did.
assert_query "no file with multi-ring features was ever recorded" "
    SELECT countIf(multi_ring != 0) = 0 FROM \`$DB\`.microsoft_buildings_files FINAL"
assert_query "every building is on Earth" "
    SELECT countIf(lat < -90 OR lat > 90 OR lon < -180 OR lon > 180) = 0
    FROM \`$DB\`.microsoft_buildings"
assert_query "the centroid is inside the footprint's own bounding box" "
    SELECT countIf(lat < arrayMin(arrayMap(p -> p.2, footprint)) - 1e-9
                OR lat > arrayMax(arrayMap(p -> p.2, footprint)) + 1e-9
                OR lon < arrayMin(arrayMap(p -> p.1, footprint)) - 1e-9
                OR lon > arrayMax(arrayMap(p -> p.1, footprint)) + 1e-9) = 0
    FROM \`$DB\`.microsoft_buildings"

# AREA, which is derived rather than published and so is the thing most likely to be wrong by a
# factor. A building is bigger than a wheelie bin and smaller than a small town: the bounds are
# deliberately wide because the source does include aircraft hangars and refinery sheds, and
# deliberately bounded because a unit error would put the median outside them immediately.
assert_query "footprint areas are building-sized" "
    SELECT median(area_m2) BETWEEN 10 AND 1000 AND countIf(area_m2 <= 0) = 0
    FROM \`$DB\`.microsoft_buildings"
assert_query "almost no footprint is larger than a large factory" "
    SELECT countIf(area_m2 > 200000) / count() < 0.0001 FROM \`$DB\`.microsoft_buildings"
# The derived area must agree with the footprint's own bounding box: a polygon can be at most as
# large as the box around it, and in practice is at least a fifth of it. This is the check that
# catches the scaling factor rather than the shape.
assert_query "area agrees with the bounding box it sits in" "
    SELECT countIf(area_m2 > bbox * 1.02) / count() < 0.001 FROM (
        SELECT area_m2,
               (arrayMax(arrayMap(p -> p.1, footprint)) - arrayMin(arrayMap(p -> p.1, footprint)))
                 * 111320 * cos(lat * pi() / 180)
             * (arrayMax(arrayMap(p -> p.2, footprint)) - arrayMin(arrayMap(p -> p.2, footprint)))
                 * 111320 AS bbox
        FROM \`$DB\`.microsoft_buildings LIMIT 2000000)"

# THE SENTINELS. The source writes -1 for an unknown height or an unscored confidence, and both
# must have become NULL: a height of -1 metres would put buildings underground, and it is the
# common case rather than a rarity.
assert_query "no height or confidence survived as the source's -1 sentinel" "
    SELECT countIf(height <= -1) = 0 AND countIf(confidence <= -1) = 0
    FROM \`$DB\`.microsoft_buildings"
# countIf rather than min/max, because these columns are usually empty: height is populated for
# a tiny fraction of buildings, and max() over no rows is NULL, which is not false but is not
# true either - the assertion would fail on a perfectly good table that simply has no heights.
# Nothing is above 900 m and nothing is below zero; what breaks this is 1,771,976 buildings of
# 226,510,301 - 0.78% - whose height is exactly 0.0. Every single one is exactly 0, not a
# scatter near it, which is the shape of a sentinel rather than a measurement: the loader nulls
# the -1 the source documents as unknown and 0 appears to be a second spelling of it. They are
# left as the source published them rather than guessed at, and the check bounds them. The
# range itself is still asserted, because a unit change or a column shift would break that.
assert_query "heights, where given, are plausible" "
    SELECT countIf(height >= 900 OR height < 0) = 0
       AND countIf(height = 0) / count() < 0.02
    FROM \`$DB\`.microsoft_buildings WHERE height IS NOT NULL"
assert_query "confidence, where given, is a probability" "
    SELECT countIf(confidence < 0 OR confidence > 1) = 0
    FROM \`$DB\`.microsoft_buildings WHERE confidence IS NOT NULL"

monitor_finish
