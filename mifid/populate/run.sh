#!/usr/bin/env bash
# runner: inline
# mode: once
# There is no history to load: the venues delete the files after a day or two. This collects what is
# still there, and update/run.sh keeps doing so.
exec "$(dirname "${BASH_SOURCE[0]}")/../update/run.sh"
