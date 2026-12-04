-- How repositories tag their images: only `latest`, versions, commit hashes, or no `latest` at all.
--
-- One classification per repository, from the tag names it had in May 2020.
SELECT
    multiIf(
        length(names) = 1 AND names[1] = 'latest', 'only latest',
        NOT has(names, 'latest'), 'no latest',
        arrayExists(n -> match(n, '^[0-9a-f]{7,40}$'), names), 'latest + commit hashes',
        arrayExists(n -> match(n, '^v?[0-9]+\\.[0-9]+'), names), 'latest + version numbers',
        'latest + other names') AS practice,
    count() AS repositories,
    round(avg(length(names)), 1) AS avg_tags
FROM
(
    SELECT image_name, groupUniqArray(tag_name) AS names
    FROM docker_hub_2020_tags
    GROUP BY image_name
)
GROUP BY practice
ORDER BY repositories DESC;
