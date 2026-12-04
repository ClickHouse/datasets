#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 40 1 * * 2
# timeout: 48h
# disk: 80G
# Weekly. Unstable moves - a few hundred uploads a day - but re-reading 135 GB to catch them
# daily would be four terabytes a month through someone else's CDN for a few percent of the
# rows. A run that finds the archive unchanged exits having downloaded four index files.
#
# The whole thing is replaced. Packages leave unstable (removed, renamed, superseded by a new
# source name) and appending would keep source Debian no longer ships.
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

log "done: $(table_rows debian_packages) source packages, $(table_rows debian_lines) lines"
