-- The age of what gets cited. The long tail matters: a reference list is not only last year's work.
SELECT
    age_years,
    count() AS references
FROM (
    SELECT toYear(w.published) - r.year AS age_years
    FROM crossref_references AS r
    INNER JOIN crossref_works AS w USING (doi)
    WHERE r.year > 1800 AND w.published IS NOT NULL
)
WHERE age_years BETWEEN 0 AND 60
GROUP BY age_years
ORDER BY age_years
FORMAT Chart
SETTINGS chart_type = 'bar';
