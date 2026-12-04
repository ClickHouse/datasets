-- Which base images Dockerfiles started from, year by year.
--
-- Every committed version of every Dockerfile in the git repositories behind the images, taking the
-- image of its first FROM line without the tag. A multi-stage build counts its first stage only.
WITH extract(content, '(?im)^\\s*FROM\\s+(?:--platform=\\S+\\s+)?([^\\s:@]+)') AS base
SELECT
    toYear(committer_committed_at) AS year,
    count() AS dockerfile_versions,
    topK(10)(base) AS top_base_images
FROM docker_hub_2020_dockerfiles
WHERE committer_committed_at IS NOT NULL AND base != ''
GROUP BY year
ORDER BY year;
