#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 30d
# Copies default.cpp from the ClickHouse Cloud service in AI_CH_* (config.env) in units of its parts, each staged locally, checked by count and content hash, and inserted with a deduplication token.
#
# The source is ORDER BY (org, repo, file_path, file_name), the same as ours, but the unit is
# still a range of part offsets rather than of the key: lib/cloud-staged.sh explains why one
# mechanism serves both kinds of source, and a key range would need its own boundary sampling.
# Units are balanced on `size` at CPP_UNIT_BYTES of file content each.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$REPO_ROOT/lib/cloud-import.sh"
source "$REPO_ROOT/lib/cloud-staged.sh"
ensure_prereqs clickhouse
CLOUD_PREFIX=AI
cloud_require
create_tables

CS_SRC=cpp
CS_DST=cpp
CS_SELECT="org, repo, branch, size, num_lines, num_nonempty_lines, file_path, file_name, ext, sha1, content"
CS_CHECK="sum(cityHash64(org, repo, branch, file_path, file_name, content))"
CS_SIZE="size"
CS_UNIT_BYTES="${CPP_UNIT_BYTES:-34359738368}"
# Blocks cut by bytes: ~13 KiB a file on average, but a file can be tens of megabytes.
CS_BLOCK_ROWS=0
CS_BLOCK_BYTES=1073741824

cs_prepare
cs_plan
cs_run_units "${CPP_PARALLEL:-3}" || die "not every unit is done; re-run to continue"
cs_verify_total
