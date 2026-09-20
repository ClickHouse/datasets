#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 40 5 * * *
# timeout: 20h
# The measurements are published once a day, so this looks at this month and last and loads whatever
# is new. Everything before that is populate/run.sh, which is the same script without the blinkers.
exec env OPENINTEL_RECENT=1 "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/populate/run.sh"
