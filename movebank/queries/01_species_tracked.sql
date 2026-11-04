-- What has been tracked, and how much of it: species, individuals and fixes.
SELECT taxon, uniqExact(study_id) AS studies, uniqExact(individual) AS individuals, count() AS fixes,
       toDate(min(time)) AS first, toDate(max(time)) AS last
FROM movebank_events
WHERE taxon != ''
GROUP BY taxon
ORDER BY fixes DESC
LIMIT 1000;
