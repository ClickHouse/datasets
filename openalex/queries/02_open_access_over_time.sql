-- The open access transition, measured across the whole corpus rather than one publisher's
-- catalogue. oa_status splits it further: gold is a fully OA journal, hybrid is an OA article in a
-- subscription journal, green is a repository copy, diamond is OA with no author charge.
SELECT publication_year AS year,
       count() AS works,
       round(countIf(is_oa) / count(), 3) AS oa_share,
       round(countIf(oa_status = 'gold') / count(), 3) AS gold,
       round(countIf(oa_status = 'green') / count(), 3) AS green,
       round(countIf(oa_status = 'hybrid') / count(), 3) AS hybrid,
       round(countIf(oa_status = 'diamond') / count(), 3) AS diamond
FROM openalex_works
WHERE publication_year BETWEEN 2000 AND 2025
GROUP BY year
ORDER BY year
FORMAT Chart
SETTINGS chart_y = 'gold, green, hybrid, diamond';
