-- What follows "president": the most common three-word phrases starting with it, by year - a prefix of the sort key is still a range read
SELECT toYear(time) AS year, ngram, sum(count) AS c
FROM datasets.gdelt_tv_ngrams
WHERE n = 3 AND startsWith(ngram, 'president ')
GROUP BY year, ngram
ORDER BY year, c DESC
LIMIT 5 BY year;
