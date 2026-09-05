#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows amplab_rankings_tiny 1000
assert_min_rows amplab_uservisits_tiny 10000
assert_min_rows amplab_rankings_1node 18000000
assert_min_rows amplab_uservisits_1node 155000000
assert_min_rows amplab_rankings_5nodes 90000000
assert_min_rows amplab_uservisits_5nodes 750000000
monitor_finish
