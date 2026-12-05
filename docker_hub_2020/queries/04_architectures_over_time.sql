-- Which CPU architectures tags were pushed for, by the year of the push.
--
-- One row of docker_hub_2020_tags is one platform of one tag, so a multi-platform tag counts once
-- per architecture. Tags Docker Hub listed without image details have no architecture and are left
-- out: 151,068 of 2015's 151,076 rows and 222,196 (18%) of 2016's.
SELECT
    toYear(last_updated) AS year,
    count() AS tag_platforms,
    round(countIf(architecture = 'amd64') / count(), 4) AS amd64,
    round(countIf(architecture = 'arm64') / count(), 4) AS arm64,
    round(countIf(architecture = 'arm') / count(), 4) AS arm,
    round(countIf(os = 'windows') / count(), 4) AS windows,
    topKIf(5)(architecture, architecture NOT IN ('amd64', 'arm64', 'arm', '')) AS others
FROM docker_hub_2020_tags
WHERE last_updated IS NOT NULL AND architecture != ''
GROUP BY year
ORDER BY year;
