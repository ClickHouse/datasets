-- What the news was about. The GKG packs themes as a semicolon-separated list, so splitting at
-- query time is the idiom - the column stays verbatim and addressable.
SELECT theme, count() AS articles
FROM (
    SELECT arrayJoin(splitByChar(';', v1_themes)) AS theme
    FROM gdelt_gkg
    WHERE date >= now() - INTERVAL 7 DAY AND v1_themes != ''
)
WHERE theme != ''
GROUP BY theme ORDER BY articles DESC LIMIT 1000;
