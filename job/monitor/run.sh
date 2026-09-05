#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_query "cast_info has 36.2 M rows" "SELECT count() = 36244344 FROM \`$DB\`.job_cast_info"
assert_query "title has 2.5 M rows" "SELECT count() = 2528312 FROM \`$DB\`.job_title"
assert_query "movie_info has 14.8 M rows" "SELECT count() = 14835720 FROM \`$DB\`.job_movie_info"
for t in aka_name aka_title char_name comp_cast_type company_name company_type complete_cast info_type keyword kind_type link_type movie_companies movie_info_idx movie_keyword movie_link name person_info role_type; do
    assert_min_rows "job_$t" 1
done
monitor_finish
