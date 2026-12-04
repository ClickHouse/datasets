#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 120h
# disk: 100G
# The source of every stable release, 1.1 buzz to 13 trixie, into debian_release_packages,
# debian_release_files and debian_release_lines - or only the releases named in
# DEB_RELEASES_ONLY. The weekly update runs the same thing after sid, where an archived release
# is an index download and a matching fingerprint; this is for the first load, some 640 GB of
# tarballs, mostly from archive.debian.org.
#
# Release by release, oldest first, each with its own staging tables and pinned index, each put
# live as soon as it is loaded. A run that dies resumes the release it was in, from the chunk it
# was on.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3 xz bzip2 gzip
create_tables

debian_releases_run ${DEB_RELEASES_ONLY:-}

log "done: $(ch_query "SELECT count(), uniqExact(release) FROM \`$DB\`.debian_release_packages" | tr '\t' ' ') (packages, releases), $(table_rows debian_release_lines) lines"
