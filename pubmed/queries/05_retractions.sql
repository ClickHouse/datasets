-- Retractions, which PubMed records as a publication type on the retracted article itself.
-- The lag is the interesting part: how long the literature carried the paper before the
-- notice appeared.
SELECT toYear(pub_date) AS published,
       count() AS retracted,
       round(avg(dateDiff('day', pub_date, date_revised)) / 365.25, 1) AS mean_years_to_revision
FROM pubmed FINAL
WHERE deleted = 0
  AND has(publication_types, 'Retracted Publication')
  AND published BETWEEN 1990 AND toYear(today())
GROUP BY published
ORDER BY published
FORMAT Chart
SETTINGS chart_y = 'retracted';
