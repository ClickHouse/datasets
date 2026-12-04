#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 96h
# disk: 100G
# Every stable release, 1.1 buzz to 13 trixie, into debian_binary_release_files and
# debian_binary_release_packages - or only the releases named in DEB_RELEASES_ONLY. The weekly
# update runs the same thing after sid, where every release but a supported one with a new point
# release is an index download and a matching fingerprint; this is for the first load, which is
# some 670 GB of .debs, mostly from archive.debian.org.
#
# Release by release, oldest first, each with its own staging tables and pinned index, and each
# put live as soon as it is loaded. A run that dies resumes the release it was in.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3 xz bzip2 gzip
create_tables

debian_binary_releases_run ${DEB_RELEASES_ONLY:-}

log "done: $(ch_query "SELECT count(), uniqExact(release) FROM \`$DB\`.debian_binary_release_packages" | tr '\t' ' ') (packages, releases), $(table_rows debian_binary_release_files) entries"
