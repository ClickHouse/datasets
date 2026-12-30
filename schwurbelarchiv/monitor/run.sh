#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# A frozen file (Zenodo 25108286, version 2.1, MD5-checked at download): counts are exact, and the
# ones the authors state are checked against what they state.
T="\`$DB\`.schwurbelarchiv"
assert_query "57,793,448 rows, 54,051,894 of them not duplicates" "SELECT count() = 57793448 AND countIf(NOT is_duplicate) = 54051894 FROM $T"
assert_query "349,463 distinct authors outside the duplicates" "SELECT uniqExact(author) = 349463 FROM $T WHERE NOT is_duplicate"
assert_query "2,952 channels and 2,883 groups" "
    SELECT uniqExactIf(chat_name, chat_type = 'channel') = 2952 AND uniqExactIf(chat_name, chat_type = 'group') = 2883 FROM $T"
assert_unique schwurbelarchiv uuid
assert_query "1,838,910 conspiracy messages, 30,814,143 not classified" "SELECT countIf(is_conspiracy) = 1838910 AND countIf(is_conspiracy IS NULL) = 30814143 FROM $T"
assert_query "dates are inside 2015-09-23 .. 2022-08-05, one is missing" "
    SELECT min(posting_date) = '2015-09-23 19:14:20' AND max(posting_date) = '2022-08-05 04:25:54' AND countIf(posting_date IS NULL) = 1 FROM $T"
assert_query "15,612,230 replies" "SELECT countIf(replied_to IS NOT NULL) = 15612230 FROM $T"
assert_query "no link is an e-mail address or a phone number" "
    SELECT countIf(website LIKE '%@%' OR match(link_url, '(?i)^\\\\s*(mailto:|tel:|https?://[^/?#]*@).') OR match(fwd_link_url, '(?i)^\\\\s*(mailto:|tel:|https?://[^/?#]*@).')) = 0 FROM $T"
monitor_finish
