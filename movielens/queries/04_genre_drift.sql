-- What people rated, by genre and year: the share of each year's ratings that went to films of
-- each genre, in ml-32m.
--
-- A film has several genres, so the shares in a year add up to more than one. Read across a
-- row rather than down a column: the question is how a genre's share moves. Drama holds at
-- about 43% for thirty years. Science fiction nearly doubles (11.8% of 1996's ratings, 20.7%
-- of 2023's), and fantasy, animation and horror rise with it; romance falls from 22% to 13%,
-- and the musical and the western fade to almost nothing. IMAX is a genre too, from ml-10m on.
SELECT
    genre,
    round(countIf(year = 1996) / any(n1996), 3) AS y1996,
    round(countIf(year = 2003) / any(n2003), 3) AS y2003,
    round(countIf(year = 2010) / any(n2010), 3) AS y2010,
    round(countIf(year = 2016) / any(n2016), 3) AS y2016,
    round(countIf(year = 2023) / any(n2023), 3) AS y2023
FROM
(
    SELECT toYear(r.timestamp) AS year, arrayJoin(m.genres) AS genre
    FROM movielens_ratings AS r
    INNER JOIN movielens_movies AS m USING (release, movie_id)
    WHERE release = 'ml-32m' AND toYear(r.timestamp) IN (1996, 2003, 2010, 2016, 2023)
)
CROSS JOIN
(
    SELECT
        countIf(toYear(timestamp) = 1996) AS n1996, countIf(toYear(timestamp) = 2003) AS n2003,
        countIf(toYear(timestamp) = 2010) AS n2010, countIf(toYear(timestamp) = 2016) AS n2016,
        countIf(toYear(timestamp) = 2023) AS n2023
    FROM movielens_ratings WHERE release = 'ml-32m'
)
GROUP BY genre
ORDER BY y2023 DESC;
