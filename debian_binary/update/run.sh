#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 40 1 * * 4
# timeout: 48h
# disk: 100G
# Weekly, on Thursday, two days after the source dataset's Tuesday run, so the two big downloads
# from deb.debian.org do not overlap. sid moves every day, so in practice every run reloads:
# 167 GB of .debs through the CDN, the same order as the source dataset's weekly 135 GB.
#
# The whole thing is replaced. Packages leave unstable - removed, renamed, a library's soname
# bumped - and appending would keep binaries Debian no longer ships.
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
