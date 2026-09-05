#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 0 13 * * *
# timeout: 12h
# MarineCadastre publishes daily files with a delay of a few weeks to months; load whatever is new.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
exec "$(dirname "${BASH_SOURCE[0]}")/../populate/run.sh"
