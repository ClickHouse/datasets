#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 72h
# Loads every quarter of the three DB1B tables from 1993 Q1 to the latest quarter released: the
# PREZIP files first (Ticket and Market from 2000, Coupon from 2001 - 302 files, 28.4 GB as of
# 2026-11-27), then 1993-2000, which BTS builds on request through its download form, one state
# at a time: about six minutes for a quarter of tickets and twenty for one of coupons, some twenty
# hours for the 88 table-quarters together.
#
# One table-quarter at a time, each recorded in db1b_quarters once it has been checked. It resumes
# from that ledger, so stopping and restarting costs only the quarter in flight, which is cleared
# before it is loaded again.
#
# DB1B_FROM / DB1B_KINDS narrow it for a smoke test (DB1B_FROM=2025 DB1B_KINDS=Ticket); the
# default is everything.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse python3 curl wget unzip
create_tables
db1b_run
log "done: $(table_rows db1b_tickets) tickets, $(table_rows db1b_markets) markets, $(table_rows db1b_coupons) coupons"
