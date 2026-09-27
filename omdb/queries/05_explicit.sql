-- How much of the catalogue is marked explicit, and whether the clean version exists alongside it.
-- A track can carry two playbacks, one of each, which is why they are a table rather than a flag.
SELECT
    is_explicit,
    count() AS playbacks,
    countIf(audio_ytid != '') AS with_audio,
    countIf(video_ytid != '') AS with_video,
    round(100 * count() / (SELECT count() FROM omdb_playbacks), 2) AS pct
FROM omdb_playbacks
GROUP BY is_explicit
ORDER BY playbacks DESC;
