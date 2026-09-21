#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 20 6 * * *
# timeout: 2h
# The source updates daily, and ideally within the hour of a match finishing. The database is small
# enough that keeping up means rebuilding it, which also picks up the corrections they make to
# matches already played.
exec "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/populate/run.sh"
