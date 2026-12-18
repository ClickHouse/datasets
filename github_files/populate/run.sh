#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 120d
# Copies default.github_files from the ClickHouse Cloud service in AI_CH_* (config.env) in units of its parts, each staged locally, checked by count and content hash, and inserted with a deduplication token.
#
# 10.9 B files, 281 TiB compressed and 472 TiB of content - by far the largest table in the
# collection, and the copy is weeks long: run it as a systemd unit (docs: long loads), and stop it
# with `touch $STATE_DIR/stop`, which lets the units in flight finish.
#
# At the source `sha1` and `is_valid_utf8` are MATERIALIZED, so `SELECT *` would not carry them;
# they are named, and ours are ordinary columns, copied rather than recomputed over 472 TiB.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$REPO_ROOT/lib/cloud-import.sh"
source "$REPO_ROOT/lib/cloud-staged.sh"
ensure_prereqs clickhouse
CLOUD_PREFIX=AI
cloud_require
create_tables

CS_SRC=github_files
CS_DST=github_files
CS_SELECT="path, size, content, sha1, is_valid_utf8"
CS_CHECK="sum(cityHash64(path, content, sha1, is_valid_utf8))"
CS_SIZE="size"
CS_UNIT_BYTES="${GITHUB_FILES_UNIT_BYTES:-34359738368}"
CS_BLOCK_ROWS=0
CS_BLOCK_BYTES=1073741824

cs_prepare
cs_plan
cs_run_units "${GITHUB_FILES_PARALLEL:-4}" || die "not every unit is done; re-run to continue"
cs_verify_total
