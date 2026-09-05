#!/usr/bin/env bash
# runner: machine
# cpu: 4
# memory: 16G
# aws-role: fleet
# mode: cron
# schedule: 0 3 1 * *
# timeout: 240h
# Monthly: fetch repositories that crossed the star threshold since the last run (same coordinator as populate).
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
exec "$(dirname "${BASH_SOURCE[0]}")/../populate/run.sh"
