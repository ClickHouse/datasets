#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 60d
# Copies everything the crawler had fetched when the first run started. The work is in history/run.sh, which has a lock of its own so that the hourly update runs beside it for the days it takes.
exec "$(dirname "${BASH_SOURCE[0]}")/../history/run.sh" "$@"
