-- The three most-played artists of each year
SELECT year, groupArray(3)((artist, plays)) AS top3
FROM
(
    SELECT toYear(airdate) AS year, artist, count() AS plays
    FROM kexp_plays FINAL
    WHERE play_type = 'trackplay' AND artist != ''
    GROUP BY year, artist
    ORDER BY year, plays DESC
)
GROUP BY year
ORDER BY year;
