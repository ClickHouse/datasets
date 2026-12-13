-- The programmes behind the chyrons. The show identifier is <channel>_<YYYYMMDD>_<HHMMSS>_<title>,
-- so the title is everything after the third underscore. Hours of chyron per programme in the last
-- year, with a link to one moment of it on the TV News Archive.
SELECT
    channel,
    replaceAll(arrayStringConcat(arraySlice(splitByChar('_', show), 4), '_'), '_', ' ') AS programme,
    round(sum(duration) / 3600) AS hours,
    'https://archive.org/details/' || any(show) || '/start/' || toString(any(show_offset)) AS a_clip
FROM third_eye_chyrons
WHERE time >= now() - INTERVAL 1 YEAR AND show != ''
GROUP BY channel, programme
ORDER BY hours DESC
LIMIT 1000;
