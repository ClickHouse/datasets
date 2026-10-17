-- What OpenAlex has that Crossref does not. Crossref indexes what publishers registered a DOI for;
-- OpenAlex adds everything else it can find — repository preprints, theses, datasets, and a long
-- tail of journals that never registered DOIs at all.
SELECT type,
       count() AS works,
       countIf(doi = '') AS without_doi,
       round(countIf(doi = '') / count(), 3) AS share_without_doi
FROM openalex_works
WHERE publication_year BETWEEN 2015 AND 2024
GROUP BY type
ORDER BY works DESC
LIMIT 20;
