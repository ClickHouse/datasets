#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows mgbench_logs1 20000000
assert_min_rows mgbench_logs2 70000000
assert_min_rows mgbench_logs3 100000000
monitor_finish
