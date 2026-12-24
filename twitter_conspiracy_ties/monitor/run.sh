#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# A frozen file (Zenodo 19016530, MD5-checked at download), so every count is exact.
T="\`$DB\`.twitter_conspiracy_ties"
assert_query "38,854,387 rows" "SELECT count() = 38854387 FROM $T"
assert_query "73,593,003 contacts, 189,975 of them conspiracy" "SELECT sum(conspiracy_count) = 189975 AND sum(other_count) = 73403028 FROM $T"
assert_query "19,448,761 pairs of accounts" "SELECT count() = 19448761 FROM (SELECT 1 FROM $T GROUP BY account_a, account_b)"
assert_query "1,151,036 accounts: no two share a hash" "
    SELECT uniqExact(account) = 1151036 FROM $T ARRAY JOIN [account_a, account_b] AS account"
assert_unique twitter_conspiracy_ties "account_a, account_b, week, contact_type"
assert_query "80 weeks, 120 .. 199, all Mondays" "SELECT min(week) = 120 AND max(week) = 199 AND uniqExact(week) = 80 AND countIf(toDayOfWeek(week_start) != 1) = 0 FROM $T"
assert_query "pair_week_contacts is the pair's total over the types" "
    SELECT count() = 0 FROM (SELECT sum(conspiracy_count + other_count) AS s, any(pair_week_contacts) AS t FROM $T GROUP BY account_a, account_b, week) WHERE s != t"
monitor_finish
