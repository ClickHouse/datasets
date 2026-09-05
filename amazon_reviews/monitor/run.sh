#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows amazon_reviews 150000000
assert_query "star ratings are 1..5" "SELECT min(star_rating) = 1 AND max(star_rating) = 5 FROM \`$DB\`.amazon_reviews"
assert_query "covers 1995-2015" "SELECT toYear(min(review_date)) <= 1996 AND toYear(max(review_date)) >= 2015 FROM \`$DB\`.amazon_reviews"
monitor_finish
