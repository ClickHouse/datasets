-- The most popular series right now, and how far each has moved in a year.
--
-- popularity_global is a rank (1 is the top); the history map holds the rank 1d, 1w, 1mo, 3mo,
-- 6mo and 1y ago. A positive change is a climb.
SELECT
    popularity_global AS rank,
    title,
    type,
    status,
    round(rating, 1) AS rating,
    popularity_global_history['1y'] - popularity_global AS climbed_in_a_year,
    arrayStringConcat(authors, ', ') AS authors
FROM mangabaka_series
WHERE state = 'active' AND popularity_global IS NOT NULL
ORDER BY popularity_global
LIMIT 1000;
