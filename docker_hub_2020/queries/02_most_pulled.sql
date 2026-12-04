-- The most pulled repositories on Docker Hub in May 2020.
--
-- Pull counts are Docker Hub's lifetime totals at the moment of the crawl. Official images live under
-- the `library` namespace.
SELECT
    image_name,
    pull_count,
    star_count,
    tags_count,
    toDate(created_at) AS created,
    short_description
FROM docker_hub_2020_images
ORDER BY pull_count DESC
LIMIT 50;
