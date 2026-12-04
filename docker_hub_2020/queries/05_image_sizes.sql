-- How big amd64 images were, by the year they were pushed.
--
-- Compressed sizes, as Docker Hub reports them for one platform of one tag; -1 means Docker Hub did
-- not know. The median moves more slowly than the mean, which a few huge images drag up.
SELECT
    toYear(last_updated) AS year,
    count() AS images,
    formatReadableSize(quantile(0.5)(image_size)) AS median,
    formatReadableSize(quantile(0.9)(image_size)) AS p90,
    formatReadableSize(avg(image_size)) AS mean
FROM docker_hub_2020_tags
WHERE architecture = 'amd64' AND image_size > 0 AND last_updated IS NOT NULL
GROUP BY year
ORDER BY year;
