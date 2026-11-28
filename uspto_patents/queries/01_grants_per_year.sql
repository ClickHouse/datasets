-- US patents granted per year since 1976, by kind. Utility grants roughly quadrupled between the
-- late 1970s and the 2010s. withdrawn = true marks numbers that were assigned and pulled before
-- issue; they stay in the table so the numbering has no holes, and are left out here.
SELECT toYear(patent_date) AS year,
       countIf(patent_type = 'utility') AS utility,
       countIf(patent_type = 'design') AS design,
       countIf(patent_type = 'plant') AS plant,
       countIf(patent_type = 'reissue') AS reissue,
       count() AS total
FROM uspto_patents_g_patent
WHERE NOT ifNull(withdrawn, false)
GROUP BY year
ORDER BY year;
