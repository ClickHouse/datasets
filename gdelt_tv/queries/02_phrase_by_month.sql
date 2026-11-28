-- How often "climate change" was said on each channel, by month: a phrase lookup reads only its own slice of the sort key
SELECT toStartOfMonth(time) AS month, station, sum(count) AS mentions
FROM datasets.gdelt_tv_ngrams
WHERE n = 2 AND ngram = 'climate change'
GROUP BY month, station
ORDER BY month, mentions DESC;
