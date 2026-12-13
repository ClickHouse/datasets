-- The history Docker Hub does not keep: the tags that have pointed at the most digests.
--
-- Docker Hub only knows where a tag points now. The collector writes a row each time it finds a
-- tag at a new digest, so a moving tag like `latest` accumulates its past. To follow one tag:
--   SELECT tag_last_pushed, digest, full_size FROM docker_hub_tags
--   WHERE repo = 'library/python' AND tag = 'latest' ORDER BY tag_last_pushed DESC
SELECT
    repo,
    tag,
    count() AS digests_seen,
    min(tag_last_pushed) AS first_push_seen,
    max(tag_last_pushed) AS last_push_seen
FROM docker_hub_tags
WHERE via = 'live'
GROUP BY repo, tag
ORDER BY digests_seen DESC
LIMIT 1000;
