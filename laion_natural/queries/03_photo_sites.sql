-- The websites with the most natural photographs, and how natural they score on average.
SELECT domain, count() AS photos, round(avg(natural_score), 3) AS avg_natural_score
FROM laion_natural
GROUP BY domain
ORDER BY photos DESC
LIMIT 1000;
