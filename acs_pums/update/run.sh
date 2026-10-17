#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 25 9 * * 4
# timeout: 72h
# Weekly. The Census Bureau publishes PUMS once a year, in October for the previous year's
# 1-year file and in December for the 5-year, so this finds something twice a year and nothing
# the other fifty weeks.
#
# A NEW VINTAGE MAY ADD COLUMNS, and the tables will not have them. The loader names its columns
# in the INSERT, so an unknown one is dropped rather than shifting everything right - which is
# the safe failure, but it is still a column silently missing. acs_pums_variables records what
# the dictionary said, so the check is:
#
#   SELECT name FROM datasets.acs_pums_variables WHERE vintage = <new> AND record_type = 'person'
#   AND name NOT IN (SELECT name FROM system.columns WHERE table = 'acs_pums_person')
#
# The monitor runs exactly that.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
exec "$DATASET_DIR/populate/run.sh"
