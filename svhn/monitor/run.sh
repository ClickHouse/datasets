#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_query "all 630,420 images are loaded" "SELECT count() = 630420 FROM \`$DB\`.svhn"
assert_query "each split has the count the dataset page states" "
    SELECT countIf(split = 'train') = 73257 AND countIf(split = 'test') = 26032
       AND countIf(split = 'extra') = 531131 AND uniqExact(split) = 3
    FROM \`$DB\`.svhn"
assert_query "each image appears once" "SELECT uniqExact(split, id) = count() FROM \`$DB\`.svhn"
assert_query "ids run from 0 without gaps in every split" "
    SELECT countIf(max_id + 1 != n) = 0 FROM (
        SELECT split, max(id) AS max_id, count() AS n FROM \`$DB\`.svhn GROUP BY split)"

# The classes are unbalanced the way house numbers are - ones are nearly a fifth of everything -
# so a total check cannot tell a shuffled or truncated split from a correct one. These are the
# per-digit counts of the source files, measured on load, 0 to 9.
assert_query "each split has the per-label counts of the source" "
    SELECT countIf(c != expected) = 0 FROM (
        SELECT split, groupArray(c) AS c,
               multiIf(split = 'train', [4948, 13861, 10585, 8497, 7458, 6882, 5727, 5595, 5045, 4659],
                       split = 'test',  [1744, 5099, 4149, 2882, 2523, 2384, 1977, 2019, 1660, 1595],
                                        [45550, 90560, 74740, 60765, 50633, 53490, 41582, 43997, 35358, 34456]) AS expected
        FROM (SELECT split, label, count() AS c FROM \`$DB\`.svhn GROUP BY split, label ORDER BY split, label)
        GROUP BY split)"

# The source writes zero as 10. A 10 here means the relabelling was lost.
assert_query "labels are the digits 0-9" "SELECT countIf(label > 9) = 0 FROM \`$DB\`.svhn"
assert_query "every image is 32 x 32 x 3 bytes" "SELECT countIf(length(pixels) != 3072) = 0 FROM \`$DB\`.svhn"
# An all-black or all-white crop would mean the transpose read past the image it belonged to.
assert_query "no image is blank" "
    SELECT countIf(arrayMin(p) = arrayMax(p)) = 0
    FROM (SELECT reinterpret(pixels, 'Array(UInt8)') AS p FROM \`$DB\`.svhn WHERE split = 'test')"

monitor_finish
