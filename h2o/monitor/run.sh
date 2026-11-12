#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# Exactly a billion, not at least: the generator is asked for 1e9 and anything else means the
# load lost or doubled something.
for t in h2o_g1_1e9_1e2_0_0 h2o_g1_1e9_1e1_0_0 h2o_g1_1e9_2e0_0_0 h2o_g1_1e9_1e2_0_1 h2o_g1_1e9_1e2_5_0; do
    assert_query "$t has exactly a billion rows" "SELECT count() = 1000000000 FROM \`$DB\`.\`$t\`"
done

# The group counts are the whole point of the three K variants, and a load that lost or
# duplicated rows would not change them - a load that read the wrong file would.
assert_query "the 1e2 variant has 100 groups in id1" \
    "SELECT uniqExact(id1) = 100 FROM \`$DB\`.h2o_g1_1e9_1e2_0_0"
assert_query "the 1e1 variant has 10 groups in id1" \
    "SELECT uniqExact(id1) = 10 FROM \`$DB\`.h2o_g1_1e9_1e1_0_0"
assert_query "the 2e0 variant has 2 groups in id1" \
    "SELECT uniqExact(id1) = 2 FROM \`$DB\`.h2o_g1_1e9_2e0_0_0"
# id3 draws from N/K = 10 million candidates a billion times, so all of them turn up.
# uniq rather than uniqExact: the answer only has to be the right order of magnitude and
# uniqExact over ten million groups is a gigabyte of hash table for no extra certainty.
assert_query "id3 of the 1e2 variant has N/K = 10 million groups" \
    "SELECT uniq(id3) BETWEEN 9900000 AND 10100000 FROM \`$DB\`.h2o_g1_1e9_1e2_0_0"

# v1 is sample(5), v2 sample(15), v3 runif(max=100) - the ranges are fixed by the generator.
assert_query "v1 is 1..5 and v2 is 1..15" \
    "SELECT min(v1) = 1 AND max(v1) = 5 AND min(v2) = 1 AND max(v2) = 15
     FROM \`$DB\`.h2o_g1_1e9_1e2_0_0"
# [0, 100] closed at both ends, not half-open. The generator is round(runif(N, max = 100), 6),
# and over a billion draws the rounding reaches both bounds: five rows are exactly 0 and two
# are exactly 100. A check written as `< 100` fails on correct data.
assert_query "v3 is in [0, 100] and touches both ends" \
    "SELECT min(v3) = 0 AND max(v3) = 100 FROM \`$DB\`.h2o_g1_1e9_1e2_0_0"

# The sorted variant is the only one whose rows are in key order, and that is what it is for.
# Read the head of the table in physical order - there is no sort key, so LIMIT gives the rows
# as they were written - and see whether it is already in order. A hundred thousand random
# draws from a hundred values are not going to come out sorted by accident.
assert_query "the sorted variant is sorted by id1" \
    "SELECT groupArray(id1) = arraySort(groupArray(id1))
     FROM (SELECT id1 FROM \`$DB\`.h2o_g1_1e9_1e2_0_1 LIMIT 100000)"
assert_query "the unsorted variant is not" \
    "SELECT groupArray(id1) != arraySort(groupArray(id1))
     FROM (SELECT id1 FROM \`$DB\`.h2o_g1_1e9_1e2_0_0 LIMIT 100000)"

# The NA variant is the only one with NULLs, and it must actually have them: an empty CSV field
# read with the default null representation would load as an empty string and pass every other
# check here.
assert_query "the NA variant is about 5% NULL in id1" \
    "SELECT countIf(id1 IS NULL) BETWEEN 40000000 AND 60000000 FROM \`$DB\`.h2o_g1_1e9_1e2_5_0"
assert_query "the NA variant is about 5% NULL in v1" \
    "SELECT countIf(v1 IS NULL) BETWEEN 45000000 AND 55000000 FROM \`$DB\`.h2o_g1_1e9_1e2_5_0"
assert_query "no empty strings leaked in instead of NULLs" \
    "SELECT countIf(id1 = '') = 0 FROM \`$DB\`.h2o_g1_1e9_1e2_5_0"
assert_query "the other four variants have no NULLs" \
    "SELECT countIf(id1 IS NULL) = 0 FROM \`$DB\`.h2o_g1_1e9_1e2_0_0"

assert_query "the ledger has the five active datasets" \
    "SELECT count() = 5 FROM \`$DB\`.h2o_datasets FINAL"
assert_query "every table has a ledger row naming the generator revision" \
    "SELECT count() = 5 FROM \`$DB\`.h2o_datasets FINAL WHERE length(generator_revision) = 40"

monitor_finish
