-- Where the images of DataComp are hosted. Hosts lead the sort key, and the biggest are image CDNs rather than the sites the pages were on.
SELECT domain, count() AS images, round(avg(clip_l14_similarity_score), 3) AS avg_l14
FROM datacomp
GROUP BY domain
ORDER BY images DESC
LIMIT 1000
SETTINGS optimize_aggregation_in_order = 1;
