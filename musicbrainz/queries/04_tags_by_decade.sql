-- How the vocabulary of genre moves. Tags are applied by editors to release groups; this counts them
-- against the decade of the release group's first issue.
WITH decades AS (
    SELECT
        g.id AS release_group,
        intDiv(min(c.date_year), 10) * 10 AS decade
    FROM musicbrainz_release_group AS g
    INNER JOIN musicbrainz_release AS r ON r.release_group = g.id
    INNER JOIN musicbrainz_release_country AS c ON c.release = r.id
    WHERE c.date_year BETWEEN 1920 AND toYear(today())
    GROUP BY g.id
)
SELECT
    d.decade,
    t.name AS tag,
    sum(gt.count) AS votes
FROM musicbrainz_release_group_tag AS gt
INNER JOIN decades AS d ON d.release_group = gt.release_group
INNER JOIN musicbrainz_tag AS t ON t.id = gt.tag
GROUP BY decade, tag
ORDER BY decade, votes DESC
LIMIT 1000;
