-- Coverage of "inflation" per million captioned words, by channel and year: the programme table supplies the denominator without scanning the n-grams
WITH mentions AS (
    SELECT station, toYear(time) AS year, sum(count) AS c
    FROM datasets.gdelt_tv_ngrams WHERE n = 1 AND ngram = 'inflation'
    GROUP BY station, year),
words AS (
    SELECT station, toYear(show_start) AS year, sum(words) AS w
    FROM datasets.gdelt_tv_shows GROUP BY station, year)
SELECT year, station, c AS mentions, round(c * 1e6 / w, 1) AS per_million_words
FROM mentions JOIN words USING (station, year)
WHERE w > 1e6
ORDER BY year, per_million_words DESC
LIMIT 3 BY year;
