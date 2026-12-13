-- The films and shows with the most distinct torrents, by the IMDb title the authors matched each
-- video file to. A score over 138 is the authors' own threshold for a match.
SELECT
    movieMatchTitleId AS imdb_id,
    any(movieMatchTitle) AS title,
    uniqExact(torrent_id) AS torrents,
    count() AS video_files
FROM magnetdb_files
WHERE isVideo AND matchScore > 138
GROUP BY imdb_id
ORDER BY torrents DESC
LIMIT 1000;
