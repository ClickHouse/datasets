#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 24h
# The whole dump, eight tables out of one 86 GB archive. Nothing is downloaded: the upstream links
# expire every few months, so the archive is supplied locally - OMDB_TAR, or the default path in
# lib.sh. See the README.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse python3 tar
create_tables
# Smallest first, so something is queryable early and the 60 GB of tracks comes last.
omdb_load omdb_artists        artists
omdb_load omdb_album_relation album_relation
omdb_load omdb_artist_album   artist_album
omdb_load omdb_features_track features_track
omdb_load omdb_albums         albums
omdb_load omdb_playbacks      playbacks
omdb_load omdb_artist_track   artist_track
omdb_load omdb_tracks         tracks
log "done: $(table_rows omdb_tracks) tracks, $(table_rows omdb_albums) albums, $(table_rows omdb_artists) artists"
