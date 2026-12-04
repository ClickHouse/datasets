#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 168h
# disk: 80G
# Every source package in Debian unstable, read into lines. The same code path the weekly update
# uses, so this exists only to be the first run: it creates the tables and hands over.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3 xz bzip2 gzip
create_tables

debian_run
# Then the stable releases. An archived release never changes, so each costs an index download
# and a matching fingerprint; bookworm and trixie are reloaded, their partitions only, after a
# point release.
debian_releases_run

log "done: $(table_rows debian_packages) source packages, $(table_rows debian_files) files, $(table_rows debian_lines) lines"
