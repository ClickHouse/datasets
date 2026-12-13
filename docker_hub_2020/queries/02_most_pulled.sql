-- The most pulled repositories on Docker Hub in May 2020.
--
-- Pull counts are Docker Hub's lifetime totals at the moment of the crawl. The source stored them as
-- a 32-bit integer, so the top three - portainer/portainer, v2tec/watchtower and
-- cfcommunity/slack-notification-resource - all read 2,147,483,647: more, but not how many more.
-- Official images live under the `library` namespace.
SELECT
    image_name,
    pull_count,
    star_count,
    tags_count,
    toDate(created_at) AS created,
    short_description
FROM docker_hub_2020_images
ORDER BY pull_count DESC
LIMIT 1000;
