#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows omdb_tracks 150000000
assert_min_rows omdb_albums 25000000
assert_min_rows omdb_artists 5000000
assert_min_rows omdb_playbacks 150000000

assert_query "every track has an id and a title" "
    SELECT countIf(id = '') = 0 AND countIf(title = '') / count() < 0.01
    FROM (SELECT id, title FROM \`$DB\`.omdb_tracks LIMIT 5000000)"

# An artist's id is the channel the music is published on, so it looks like one.
assert_query "artist ids are YouTube channels" "
    SELECT countIf(NOT match(id, '^UC[A-Za-z0-9_-]{22}\$')) / count() < 0.01
    FROM \`$DB\`.omdb_artists"

# A playback is the video that carries the song; without an id it points at nothing.
assert_query "playbacks name a video" "
    SELECT countIf(audio_ytid = '' AND video_ytid = '') / count() < 0.05 FROM \`$DB\`.omdb_playbacks"

# Runtimes come from the video, so a handful are absurd - an eight-hour upload of a whole discography
# counts as one track - but the mass of them has to look like songs.
assert_query "songs are the length of songs" "
    SELECT countIf(runtime_seconds BETWEEN 60 AND 600) / count() > 0.7 FROM \`$DB\`.omdb_tracks"

assert_query "album years are plausible" "
    SELECT countIf(year != 0 AND (year < 1900 OR year > toYear(today()) + 1)) / count() < 0.001
    FROM \`$DB\`.omdb_albums"

# The junction tables are the point of the schema; they have to reach the entities they name.
assert_query "artist-track links reach real artists" "
    SELECT countIf(a.id = '') / count() < 0.01 FROM (
        SELECT artist_id FROM \`$DB\`.omdb_artist_track LIMIT 1000000
    ) AS l LEFT JOIN \`$DB\`.omdb_artists AS a ON a.id = l.artist_id"

assert_query "tracks point at albums that exist" "
    SELECT countIf(al.id = '') / count() < 0.05 FROM (
        SELECT album FROM \`$DB\`.omdb_tracks WHERE album != '' LIMIT 1000000
    ) AS t LEFT JOIN \`$DB\`.omdb_albums AS al ON al.id = t.album"

monitor_finish
