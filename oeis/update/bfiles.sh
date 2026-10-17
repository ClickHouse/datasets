#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 15 */6 * * *
# timeout: 6h
# Every six hours, five hours of crawling. oeis.org asks for ten seconds between requests, so a
# run gets through about 1,800 b-files and the full 218,086 take roughly FIVE WEEKS. That is the
# schedule the site asks for, not a compromise.
#
# The five-hour budget inside a six-hour cron leaves an hour of slack so a run can never overlap
# the next one. An unfinished slice is not recorded and is simply redone, so the only cost of
# running out of time is repeating part of one slice.
#
# Once the crawl has caught up, each run finds the handful of slices whose sequences gained or
# extended a b-file since - usually a few minutes of work.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
export OEIS_BFILE_SECONDS="${OEIS_BFILE_SECONDS:-18000}"
# The manifest is rebuilt each run so that a sequence which gained a b-file is noticed.
rm -f "$WORK_DIR/oeisdata.tar.gz" "$WORK_DIR/bfile-manifest.tsv"
exec "$DATASET_DIR/populate/bfiles.sh"
