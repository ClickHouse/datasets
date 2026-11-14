#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows stackoverflow_posts 59000000
assert_min_rows stackoverflow_votes 238000000
assert_min_rows stackoverflow_comments 90000000
assert_min_rows stackoverflow_users 22000000
assert_min_rows stackoverflow_badges 51000000
assert_min_rows stackoverflow_postlinks 6500000
assert_min_rows stackoverflow_posthistory 160000000
# Not a freshness check, because there is nothing left to be fresh against. Stack Exchange
# stopped publishing to archive.org after the dump of 2024-04-07, whose Posts end on
# 2024-03-31; checked again 2026-11-14 and that is still the newest file in the item. A
# "less than 200 days old" assertion went red in October 2024 and has been red every night
# since, for a table that holds the whole of what the source ever released.
#
# What is still worth asserting is that the table reaches the end of that dump - a truncated
# or half-reloaded Posts table would fall short of it - and update/run.sh keeps watching
# archive.org's mtime monthly, so a new dump is noticed there rather than here.
assert_query "posts reach the end of the last dump Stack Exchange published" "
    SELECT max(CreationDate) >= '2024-03-31 00:00:00' FROM \`$DB\`.stackoverflow_posts"
monitor_finish
