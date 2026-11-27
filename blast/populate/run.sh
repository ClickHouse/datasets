#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 480h
# Every BLAST database that is not a subset of another (see lib.sh), volume by volume - about
# 1.6 TB of BLAST-format archives, days of work. Resumable: a volume in blast_volumes is skipped.
# BL_ONLY="pdbaa swissprot" restricts the run to those databases (for a smoke test only).
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl
command -v blastdbcmd >/dev/null || apt_install ncbi-blast+
create_tables

bl_run
