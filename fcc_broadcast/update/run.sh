#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 40 9 * * 3
# timeout: 4h
# Wednesdays: the live station directory only, replaced whole. About 19,000 requests to
# publicfiles.fcc.gov at four a second at most; a refusing host stops the run with the table
# unchanged, and the monitor's freshness check is what notices.
#
# CDBS is not touched here. It has been frozen since January 2024 - broadcast filings moved to
# LMS - and populate loads it once. LMS's own bulk files would be the live successor, but its host
# refuses this machine (see lib.sh).
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
create_tables
pf_load
