-- What is loaded, by year.
SELECT toYear(date) AS year, countIf(source = 'ccc') AS ccc, countIf(source = 'fosdem') AS fosdem,
       round(sum(duration) / 3600) AS hours, sum(sentences) AS sentences, sum(slides) AS slides
FROM conference_talks
GROUP BY year
ORDER BY year;
