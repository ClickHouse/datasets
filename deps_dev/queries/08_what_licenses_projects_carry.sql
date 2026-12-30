-- Which licenses the 5.5 million source projects behind these packages declare.
--
-- `licenses` is an array because a project may declare several, and empty for the ones that
-- declare none - which is the largest group of all, and not the same thing as public domain.
SELECT
    if(empty(licenses), '(none declared)', arrayStringConcat(arraySort(licenses), ' + ')) AS license,
    count() AS projects,
    round(100 * projects / sum(projects) OVER (), 2) AS pct
FROM deps_dev_projects
GROUP BY license
ORDER BY projects DESC
LIMIT 1000;
