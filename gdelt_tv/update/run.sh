#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 40 5 * * 1
# timeout: 24h
# Weekly, and in all likelihood it will load nothing.
#
# The TV News Archive's n-gram feed stopped on 2024-10-10, when the Internet Archive was breached
# and took its services down, and has not published a day since (checked 2026-11-28: every day
# from 2024-10-11 is 404). It is treated as frozen, but not declared dead: if GDELT resumes - or
# backfills the gap, which the daily inventories make possible - this finds it within a week and
# loads every new day. A run that finds nothing costs one 404 per day since the last loaded one,
# about 800 small requests today.
#
# The populate script does the work: it asks for every day not in the ledger, and its canary
# (the newest loaded day must still have an inventory) stops it if the source has moved.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
exec "$DATASET_DIR/populate/run.sh"
