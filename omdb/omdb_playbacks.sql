-- Where a track can actually be heard: the YouTube video that carries it. A track has up to two of
-- these, a clean one and an explicit one, which is why they are a table of their own rather than
-- columns on the track.
ATTACH TABLE datasets.omdb_playbacks UUID 'b263772a-cfff-5618-be6f-9cc977ec4dce'
(
    id String,                               -- omdb_tracks.playback_clean / playback_explicit
    audio_ytid String,                       -- the YouTube id of the audio-only rendition
    video_ytid String,                       -- and of the video
    audio_live String,                       -- set when the audio is a live recording
    is_explicit UInt8
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', min_bytes_for_wide_part = '1Gi';
