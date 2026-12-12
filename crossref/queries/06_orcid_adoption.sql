-- How many authors are identified by an ORCID rather than only a name, by year. Names collide and
-- change; this is the corpus slowly becoming resolvable.
SELECT
    toYear(published) AS year,
    count() AS works,
    sum(author_count) AS author_credits,
    sum(arrayCount(a -> notEmpty(a.4), authors)) AS with_orcid,
    round(with_orcid / author_credits, 4) AS share
FROM crossref_works FINAL
WHERE published IS NOT NULL AND year BETWEEN 2000 AND toYear(today())
GROUP BY year
ORDER BY year
FORMAT Chart
SETTINGS chart_y = 'share';
