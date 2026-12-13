-- Which platforms new images are built for: the platform images of tags pushed in the last week.
--
-- A multi-platform tag counts once per platform. `unknown/unknown` is how Docker Hub lists
-- attestation manifests (build provenance and SBOMs), which buildx attaches by default; `/` is a
-- platform image Docker Hub gives no OS or architecture for.
SELECT
    concat(images.os, '/', images.architecture, if(images.variant = '', '', concat('/', images.variant))) AS platform,
    count() AS platform_images,
    round(100 * platform_images / sum(platform_images) OVER (), 2) AS percent,
    formatReadableSize(avg(images.size)) AS avg_compressed_size
FROM docker_hub_tags
ARRAY JOIN images
WHERE tag_last_pushed >= now() - INTERVAL 7 DAY
GROUP BY platform
ORDER BY platform_images DESC
LIMIT 1000;
