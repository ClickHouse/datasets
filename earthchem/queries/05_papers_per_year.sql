-- How the literature grew: analyses and papers per five years of publication
-- Every analysis in PetDB comes from a paper. The counts follow the instruments: the microprobe
-- and XRF from the 1970s, ICP-MS trace elements from the 1990s, laser ablation after 2000.
SELECT intDiv(citation_year, 5) * 5 AS years,
       uniqExact(citation_id) AS papers,
       count() AS analyses,
       countIf(analysis_type = 'Mineral Analysis') AS mineral,
       countIf(analyzed_material = 'WHOLE ROCK') AS whole_rock,
       countIf(method_code = 'LA-ICPMS') AS laser_ablation
FROM earthchem_analyses
WHERE citation_year IS NOT NULL
GROUP BY years
ORDER BY years;
