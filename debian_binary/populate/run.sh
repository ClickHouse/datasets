#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 120h
# disk: 100G
# Every binary package of Debian unstable for amd64 and of every stable release, every file in
# them. The same code path the
# weekly update uses, so this exists only to be the first run: it creates the tables and hands
# over. Resumable - a run that dies keeps its staging table and its pinned index, and the next
# run carries on from the first chunk without a marker.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3 pip xz bzip2 gzip
create_tables

debian_binary_run
# Then the stable releases. An archived release never changes, so each costs an index download
# and a matching fingerprint; bookworm and trixie are reloaded, their partitions only, after a
# point release.
debian_binary_releases_run
# Then the ELF tables, from the files just loaded: only the objects not already in them are read
# (see debian_binary_elf_run), so a quiet week costs one scan of `head`.
debian_binary_elf_run

log "done: $(table_rows debian_binary_packages) binary packages, $(table_rows debian_binary_files) entries, $(table_rows debian_binary_release_packages) release packages, $(table_rows debian_binary_elf) ELF objects"
