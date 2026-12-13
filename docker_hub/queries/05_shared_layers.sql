-- The layers most images are built on: base images, by how many newly pushed images share them.
--
-- A layer digest is the hash of its compressed bytes, so the same base image shows up as the same
-- first layer everywhere. The instruction is the step that made it, as the image history records
-- it - for a base layer usually `ADD file:<hash> in /` or the build script of the rootfs.
-- sha256:4f4fb700ef54... (32 bytes) is the empty tar BuildKit writes for a WORKDIR that creates
-- nothing; it tops the list everywhere.
SELECT
    layers.digest AS layer_digest,
    count() AS platform_images,
    formatReadableSize(any(layers.size)) AS size,
    substring(any(layers.instruction), 1, 100) AS instruction,
    any(repo) AS example
FROM docker_hub_layers
ARRAY JOIN layers
WHERE layers.digest != ''
GROUP BY layer_digest
ORDER BY platform_images DESC
LIMIT 1000;
